package com.example.recordd

import android.Manifest
import android.annotation.SuppressLint
import android.content.AttributionSource
import android.content.Context
import android.content.ContextWrapper
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Build
import android.os.Looper
import android.os.Process
import android.util.Log
import androidx.annotation.Keep
import androidx.annotation.RequiresApi
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.MessageDigest
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong
import kotlin.math.abs
import kotlin.math.tanh
import kotlin.system.exitProcess

/**
 * Self-hosted privileged audio capture daemon executed under ADB shell (UID 2000)
 * via `app_process`. Launched by [WirelessAudioEngineManager] over loopback ADB.
 *
 * Uses a `com.android.shell` AttributionSource so AudioFlinger honors
 * `CAPTURE_AUDIO_OUTPUT` and allows digital capture of `VOICE_CALL`,
 * `VOICE_DOWNLINK`, and `VOICE_UPLINK` without root or any external app.
 *
 * Listens ONLY on `127.0.0.1` with a random ephemeral port and validates every
 * command against a per-launch 256-bit token read once from `/data/local/tmp/.recordd_token`
 * and immediately deleted on startup.
 */
@Keep
object ShellAudioDaemon {

    private const val TAG = "RecorddDaemon"

    private const val TOKEN_FILE = "/data/local/tmp/.recordd_token"
    private const val PORT_TMP_FILE = "/data/local/tmp/.recordd_port.tmp"
    private const val PORT_FILE = "/data/local/tmp/.recordd_port"
    private const val PID_FILE = "/data/local/tmp/.recordd_pid"

    private const val PREF_AUTO = 0
    private const val PREF_DUAL_FIRST = 1
    private const val PREF_VOICE_CALL_FIRST = 2

    private const val PROBE_READ_BYTES = 1600 // ~50ms at 16 kHz mono 16-bit
    private const val MAX_HEADER_BYTES = 512

    private val captureLock = Any()
    private val captureSessionGen = AtomicLong(0L)
    private val stopRequested = AtomicBoolean(false)

    @Volatile
    private var capturing = false

    @Volatile
    private var activeDescription = "NONE"

    @Volatile
    private var primaryThread: Thread? = null

    @Volatile
    private var secondaryThread: Thread? = null

    @Volatile
    private var activePrimaryRecorder: AudioRecord? = null

    @Volatile
    private var activeSecondaryRecorder: AudioRecord? = null

    @Volatile
    private var serverSocket: ServerSocket? = null

    @Volatile
    private var systemContext: Context? = null

    private lateinit var expectedTokenBytes: ByteArray

    @Keep
    @JvmStatic
    fun main(args: Array<String>) {
        // 1. Read and immediately delete the one-time auth token file.
        val tokenFile = File(TOKEN_FILE)
        val token = try {
            if (!tokenFile.exists()) {
                exitProcess(2)
            }
            tokenFile.readText(Charsets.UTF_8).trim()
        } catch (_: Throwable) {
            exitProcess(2)
        } finally {
            try {
                tokenFile.delete()
            } catch (_: Throwable) {
            }
        }

        if (token.length < 32) {
            exitProcess(2)
        }
        expectedTokenBytes = token.toByteArray(Charsets.UTF_8)

        // 2. Prepare main Looper and fake ActivityThread/systemContext so AudioRecord works reliably.
        try {
            if (Looper.getMainLooper() == null) {
                @Suppress("DEPRECATION")
                Looper.prepareMainLooper()
            }
        } catch (_: Throwable) {
        }
        systemContext = prepareSystemContext()

        // 3. Bind strictly to IPv4 loopback on an ephemeral port.
        val server = try {
            ServerSocket(0, 8, InetAddress.getByName("127.0.0.1"))
        } catch (e: Throwable) {
            System.err.println("Failed to bind loopback server socket: ${e.message}")
            exitProcess(3)
        }
        serverSocket = server

        // 4. Persist PID and publish port atomically so the launching shell script detects readiness.
        try {
            File(PID_FILE).writeText("${Process.myPid()}\n", Charsets.UTF_8)
            val tmpPort = File(PORT_TMP_FILE)
            tmpPort.writeText("${server.localPort}\n", Charsets.UTF_8)
            val finalPort = File(PORT_FILE)
            if (!tmpPort.renameTo(finalPort)) {
                finalPort.writeText("${server.localPort}\n", Charsets.UTF_8)
                tmpPort.delete()
            }
        } catch (e: Throwable) {
            System.err.println("Failed to write daemon port file: ${e.message}")
            try {
                server.close()
            } catch (_: Exception) {
            }
            exitProcess(4)
        }

        // 5. Run accept loop on a dedicated thread while keeping main thread inside Looper.loop().
        Thread({
            runAcceptLoop(server)
        }, "RecorddDaemonAccept").apply {
            isDaemon = false
            start()
        }

        try {
            Looper.loop()
        } catch (t: Throwable) {
            System.err.println("Main looper terminated: ${t.message}")
        }
    }

    private fun runAcceptLoop(server: ServerSocket) {
        while (!server.isClosed) {
            val socket = try {
                server.accept()
            } catch (_: IOException) {
                break
            } catch (_: Throwable) {
                continue
            }

            Thread({
                handleClient(socket)
            }, "RecorddDaemonClient").apply {
                isDaemon = true
                start()
            }
        }
    }

    private fun handleClient(socket: Socket) {
        var transferSocketToCapture = false
        try {
            socket.soTimeout = 5_000
            socket.tcpNoDelay = true
            val input = socket.getInputStream()
            val output = socket.getOutputStream()

            val headerLine = readLineBounded(input, MAX_HEADER_BYTES) ?: return
            val parts = headerLine.split(' ')
            if (parts.size < 2) return

            val receivedTokenBytes = parts[0].toByteArray(Charsets.UTF_8)
            if (!MessageDigest.isEqual(receivedTokenBytes, expectedTokenBytes)) {
                try {
                    Thread.sleep(150L)
                } catch (_: InterruptedException) {
                }
                return
            }

            when (parts[1]) {
                "PING" -> {
                    val hasCap = hasCaptureAudioOutputPermission()
                    writeLine(
                        output,
                        "OK PONG uid=${Process.myUid()} capture=$hasCap capturing=$capturing"
                    )
                }
                "STOP" -> {
                    stopCapture()
                    writeLine(output, "OK STOPPED")
                }
                "SHUTDOWN" -> {
                    stopCapture()
                    writeLine(output, "OK BYE")
                    try {
                        socket.close()
                    } catch (_: Exception) {
                    }
                    try {
                        serverSocket?.close()
                    } catch (_: Exception) {
                    }
                    try {
                        File(PID_FILE).delete()
                    } catch (_: Exception) {
                    }
                    exitProcess(0)
                }
                "START" -> {
                    val preferredRate = parts.getOrNull(2)?.toIntOrNull()?.takeIf { it > 0 } ?: 16_000
                    val sourcePref = parts.getOrNull(3)?.toIntOrNull() ?: PREF_AUTO
                    transferSocketToCapture = startCaptureOnSocket(
                        socket = socket,
                        output = output,
                        preferredSampleRate = preferredRate,
                        sourcePreference = sourcePref,
                    )
                }
                else -> {
                    writeLine(output, "ERR Unknown command")
                }
            }
        } catch (_: Throwable) {
        } finally {
            if (!transferSocketToCapture) {
                try {
                    socket.close()
                } catch (_: Exception) {
                }
            }
        }
    }

    private fun readLineBounded(input: InputStream, maxBytes: Int): String? {
        val buf = ByteArrayOutputStream(128)
        while (buf.size() < maxBytes) {
            val b = input.read()
            if (b < 0) {
                return if (buf.size() == 0) null else buf.toString("UTF-8").trim()
            }
            if (b == '\n'.code) {
                return buf.toString("UTF-8").trim()
            }
            if (b != '\r'.code) {
                buf.write(b)
            }
        }
        return null
    }

    private fun writeLine(output: OutputStream, line: String) {
        output.write("$line\n".toByteArray(Charsets.UTF_8))
        output.flush()
    }

    private fun hasCaptureAudioOutputPermission(): Boolean {
        val uid = Process.myUid()
        if (uid == 0) return true
        val ctx = resolveBaseContext()
        if (ctx != null) {
            return try {
                ctx.packageManager.checkPermission(
                    Manifest.permission.CAPTURE_AUDIO_OUTPUT,
                    "com.android.shell"
                ) == PackageManager.PERMISSION_GRANTED
            } catch (_: Throwable) {
                uid == 2000
            }
        }
        return uid == 2000
    }

    private fun stopCapture() {
        synchronized(captureLock) {
            captureSessionGen.incrementAndGet()
            stopRequested.set(true)
            try {
                activePrimaryRecorder?.stop()
            } catch (_: Exception) {
            }
            try {
                activeSecondaryRecorder?.stop()
            } catch (_: Exception) {
            }
            try {
                primaryThread?.join(2_000)
            } catch (_: InterruptedException) {
                Thread.currentThread().interrupt()
            }
            try {
                secondaryThread?.join(1_000)
            } catch (_: InterruptedException) {
                Thread.currentThread().interrupt()
            }
            primaryThread = null
            secondaryThread = null
            capturing = false
        }
    }

    private fun startCaptureOnSocket(
        socket: Socket,
        output: OutputStream,
        preferredSampleRate: Int,
        sourcePreference: Int,
    ): Boolean {
        synchronized(captureLock) {
            if (capturing) {
                stopCapture()
            }
            stopRequested.set(false)

            val candidateRates = listOf(preferredSampleRate, 16_000, 48_000, 44_100, 8_000)
                .filter { it > 0 }
                .distinct()

            val strategies: List<CaptureStrategy> = when (sourcePreference) {
                PREF_DUAL_FIRST -> listOf(
                    CaptureStrategy.Dual(MediaRecorder.AudioSource.VOICE_DOWNLINK, MediaRecorder.AudioSource.VOICE_UPLINK),
                    CaptureStrategy.Single(MediaRecorder.AudioSource.VOICE_CALL),
                    CaptureStrategy.Single(MediaRecorder.AudioSource.VOICE_DOWNLINK),
                )
                PREF_VOICE_CALL_FIRST -> listOf(
                    CaptureStrategy.Single(MediaRecorder.AudioSource.VOICE_CALL),
                    CaptureStrategy.Dual(MediaRecorder.AudioSource.VOICE_DOWNLINK, MediaRecorder.AudioSource.VOICE_UPLINK),
                )
                else -> listOf(
                    CaptureStrategy.Single(MediaRecorder.AudioSource.VOICE_CALL),
                    CaptureStrategy.Dual(MediaRecorder.AudioSource.VOICE_DOWNLINK, MediaRecorder.AudioSource.VOICE_UPLINK),
                    CaptureStrategy.Single(MediaRecorder.AudioSource.VOICE_DOWNLINK),
                )
            }

            for (strategy in strategies) {
                when (strategy) {
                    is CaptureStrategy.Single -> {
                        if (tryStartSingle(strategy.source, candidateRates, socket, output)) {
                            return true
                        }
                    }
                    is CaptureStrategy.Dual -> {
                        if (tryStartDual(strategy.downlinkSource, strategy.uplinkSource, candidateRates, socket, output)) {
                            return true
                        }
                    }
                }
            }

            try {
                writeLine(output, "ERR No privileged telephony source initialized")
            } catch (_: Exception) {
            }
            return false
        }
    }

    private sealed class CaptureStrategy {
        data class Single(val source: Int) : CaptureStrategy()
        data class Dual(val downlinkSource: Int, val uplinkSource: Int) : CaptureStrategy()
    }

    private fun tryStartSingle(
        source: Int,
        candidateRates: List<Int>,
        socket: Socket,
        output: OutputStream,
    ): Boolean {
        for (rate in candidateRates) {
            val recorder = createPrivilegedAudioRecord(source, rate) ?: continue
            try {
                recorder.startRecording()
                if (recorder.recordingState != AudioRecord.RECORDSTATE_RECORDING) {
                    safeRelease(recorder)
                    continue
                }

                val probe = ByteArray(PROBE_READ_BYTES)
                val probeRead = readWithRetry(recorder, probe)
                if (probeRead <= 0) {
                    Log.w(TAG, "Single source ${sourceName(source)}@$rate returned $probeRead on probe")
                    safeRelease(recorder)
                    continue
                }

                val desc = "DIGITAL:${sourceName(source)}@$rate"
                val myGen = captureSessionGen.incrementAndGet()
                activeDescription = desc
                capturing = true
                socket.soTimeout = 0
                socket.tcpNoDelay = true
                writeLine(output, "OK $desc")
                Log.i(TAG, "Started privileged capture: $desc (uid=${Process.myUid()})")

                activePrimaryRecorder = recorder
                primaryThread = Thread({
                    try {
                        output.write(probe, 0, probeRead)
                        val buf = ByteArray(maxOf(rate / 10, 1600) * 2)
                        while (!stopRequested.get()) {
                            val read = recorder.read(buf, 0, buf.size)
                            if (read > 0) {
                                output.write(buf, 0, read)
                            } else if (read < 0) {
                                Log.w(TAG, "Single read error $read on $desc")
                                break
                            }
                        }
                    } catch (_: IOException) {
                    } catch (e: Throwable) {
                        Log.e(TAG, "Single capture loop error on $desc: ${e.message}")
                    } finally {
                        if (activePrimaryRecorder === recorder) {
                            activePrimaryRecorder = null
                        }
                        safeRelease(recorder)
                        try {
                            output.flush()
                        } catch (_: Exception) {
                        }
                        try {
                            socket.close()
                        } catch (_: Exception) {
                        }
                        if (captureSessionGen.get() == myGen) {
                            capturing = false
                        }
                    }
                }, "RecorddDaemonSingle").apply {
                    priority = Thread.MAX_PRIORITY - 1
                    start()
                }

                return true
            } catch (e: Throwable) {
                Log.w(TAG, "Single source ${sourceName(source)}@$rate failed: ${e.message}")
                safeRelease(recorder)
            }
        }
        return false
    }

    private fun tryStartDual(
        downlinkSource: Int,
        uplinkSource: Int,
        candidateRates: List<Int>,
        socket: Socket,
        output: OutputStream,
    ): Boolean {
        for (rate in candidateRates) {
            val downRec = createPrivilegedAudioRecord(downlinkSource, rate) ?: continue
            var upRec: AudioRecord? = null
            var chosenUpSource = uplinkSource
            try {
                downRec.startRecording()
                if (downRec.recordingState != AudioRecord.RECORDSTATE_RECORDING) {
                    safeRelease(downRec)
                    continue
                }

                val downProbe = ByteArray(PROBE_READ_BYTES)
                val downProbeRead = readWithRetry(downRec, downProbe)
                if (downProbeRead <= 0) {
                    safeRelease(downRec)
                    continue
                }

                val upCandidates = if (uplinkSource == MediaRecorder.AudioSource.VOICE_UPLINK) {
                    listOf(
                        MediaRecorder.AudioSource.VOICE_UPLINK,
                        MediaRecorder.AudioSource.VOICE_RECOGNITION,
                        MediaRecorder.AudioSource.MIC,
                    )
                } else {
                    listOf(uplinkSource)
                }

                var upProbe = ByteArray(0)
                var upProbeRead = 0
                for (upCandidate in upCandidates) {
                    val rec = createPrivilegedAudioRecord(upCandidate, rate) ?: continue
                    try {
                        rec.startRecording()
                        if (rec.recordingState != AudioRecord.RECORDSTATE_RECORDING) {
                            safeRelease(rec)
                            continue
                        }
                        val probe = ByteArray(PROBE_READ_BYTES)
                        val read = readWithRetry(rec, probe)
                        if (read > 0) {
                            upRec = rec
                            chosenUpSource = upCandidate
                            upProbe = probe
                            upProbeRead = read
                            break
                        }
                        safeRelease(rec)
                    } catch (_: Throwable) {
                        safeRelease(rec)
                    }
                }

                val activeUpRec = upRec
                if (activeUpRec == null) {
                    safeRelease(downRec)
                    continue
                }

                val desc = "DIGITAL:DOWNLINK+${sourceName(chosenUpSource)}@$rate"
                val myGen = captureSessionGen.incrementAndGet()
                activeDescription = desc
                capturing = true
                socket.soTimeout = 0
                socket.tcpNoDelay = true
                writeLine(output, "OK $desc")
                Log.i(TAG, "Started dual-track privileged capture: $desc (uid=${Process.myUid()})")

                val ringBuffer = ShortRingBuffer(maxOf(rate / 4, 2_000))
                if (upProbeRead > 1) {
                    val samples = leBytesToShorts(upProbe, upProbeRead - (upProbeRead % 2))
                    ringBuffer.write(samples, samples.size)
                }

                val chunkBytes = maxOf(rate / 20, 800) * 2
                activePrimaryRecorder = downRec
                activeSecondaryRecorder = activeUpRec

                secondaryThread = Thread({
                    val buf = ByteArray(chunkBytes)
                    try {
                        while (!stopRequested.get()) {
                            val read = activeUpRec.read(buf, 0, buf.size)
                            if (read > 1) {
                                val even = read - (read % 2)
                                val samples = leBytesToShorts(buf, even)
                                ringBuffer.write(samples, samples.size)
                            } else if (read < 0) {
                                break
                            }
                        }
                    } catch (_: Throwable) {
                    } finally {
                        if (activeSecondaryRecorder === activeUpRec) {
                            activeSecondaryRecorder = null
                        }
                        safeRelease(activeUpRec)
                    }
                }, "RecorddDaemonUplink").apply {
                    priority = Thread.MAX_PRIORITY - 1
                    start()
                }

                primaryThread = Thread({
                    val downBuf = ByteArray(chunkBytes)
                    val upChunk = ShortArray(chunkBytes / 2)
                    try {
                        val evenDownProbe = downProbeRead - (downProbeRead % 2)
                        if (evenDownProbe > 0) {
                            val downSamples = leBytesToShorts(downProbe, evenDownProbe)
                            val probeUp = ShortArray(downSamples.size)
                            val upGot = ringBuffer.read(probeUp, downSamples.size)
                            val mixed = mixTracks(downSamples, probeUp, upGot)
                            output.write(shortsToLeBytes(mixed))
                        }

                        while (!stopRequested.get()) {
                            val read = downRec.read(downBuf, 0, downBuf.size)
                            if (read > 1) {
                                val even = read - (read % 2)
                                val downSamples = leBytesToShorts(downBuf, even)
                                val upGot = ringBuffer.read(upChunk, downSamples.size)
                                val mixed = mixTracks(downSamples, upChunk, upGot)
                                output.write(shortsToLeBytes(mixed))
                            } else if (read < 0) {
                                break
                            }
                        }
                    } catch (_: IOException) {
                    } catch (e: Throwable) {
                        Log.e(TAG, "Dual capture loop error on $desc: ${e.message}")
                    } finally {
                        stopRequested.set(true)
                        try {
                            activeUpRec.stop()
                        } catch (_: Exception) {
                        }
                        if (activePrimaryRecorder === downRec) {
                            activePrimaryRecorder = null
                        }
                        safeRelease(downRec)
                        try {
                            output.flush()
                        } catch (_: Exception) {
                        }
                        try {
                            socket.close()
                        } catch (_: Exception) {
                        }
                        if (captureSessionGen.get() == myGen) {
                            capturing = false
                        }
                    }
                }, "RecorddDaemonDownlink").apply {
                    priority = Thread.MAX_PRIORITY - 1
                    start()
                }

                return true
            } catch (e: Throwable) {
                Log.w(TAG, "Dual source at $rate failed: ${e.message}")
                safeRelease(downRec)
                upRec?.let { safeRelease(it) }
            }
        }
        return false
    }

    private fun readWithRetry(recorder: AudioRecord, buffer: ByteArray): Int {
        var attempts = 0
        while (attempts < 4 && !stopRequested.get()) {
            attempts++
            val read = recorder.read(buffer, 0, buffer.size)
            if (read > 0) return read
            if (read < 0) return read
            try {
                Thread.sleep(25)
            } catch (_: InterruptedException) {
                return 0
            }
        }
        return 0
    }

    @SuppressLint("MissingPermission")
    private fun createPrivilegedAudioRecord(source: Int, sampleRate: Int): AudioRecord? {
        val minBuf = AudioRecord.getMinBufferSize(
            sampleRate,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        )
        if (minBuf <= 0) return null
        val bufferBytes = maxOf(minBuf * 4, sampleRate * 2)

        val format = AudioFormat.Builder()
            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
            .setSampleRate(sampleRate)
            .setChannelMask(AudioFormat.CHANNEL_IN_MONO)
            .build()

        // Attempt 1: AudioRecord.Builder + ShellContext + setInternalCapturePreset (reflection)
        try {
            val builder = AudioRecord.Builder()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                builder.setContext(ShellContext(resolveBaseContext()))
            }

            val attrsBuilder = AudioAttributes.Builder()
            var presetSet = false
            try {
                val presetMethod = AudioAttributes.Builder::class.java.getMethod(
                    "setInternalCapturePreset",
                    Int::class.javaPrimitiveType
                )
                presetMethod.invoke(attrsBuilder, source)
                val setAttrsMethod = AudioRecord.Builder::class.java.getMethod(
                    "setAudioAttributes",
                    AudioAttributes::class.java
                )
                setAttrsMethod.invoke(builder, attrsBuilder.build())
                presetSet = true
            } catch (_: Throwable) {
            }
            if (!presetSet) {
                builder.setAudioSource(source)
            }

            val recorder = builder
                .setAudioFormat(format)
                .setBufferSizeInBytes(bufferBytes)
                .build()
            if (recorder.state == AudioRecord.STATE_INITIALIZED) {
                return recorder
            }
            recorder.release()
        } catch (e: Throwable) {
            Log.d(TAG, "Attempt 1 failed for ${sourceName(source)}@$sampleRate: ${e.message}")
        }

        // Attempt 2: AudioRecord.Builder + ShellContext + public setAudioSource
        try {
            val builder = AudioRecord.Builder()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                builder.setContext(ShellContext(resolveBaseContext()))
            }
            val recorder = builder
                .setAudioSource(source)
                .setAudioFormat(format)
                .setBufferSizeInBytes(bufferBytes)
                .build()
            if (recorder.state == AudioRecord.STATE_INITIALIZED) {
                return recorder
            }
            recorder.release()
        } catch (e: Throwable) {
            Log.d(TAG, "Attempt 2 failed for ${sourceName(source)}@$sampleRate: ${e.message}")
        }

        // Attempt 3: legacy AudioRecord constructor (API < 31 / fallback)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return try {
                val recorder = AudioRecord(
                    source,
                    sampleRate,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    bufferBytes
                )
                if (recorder.state == AudioRecord.STATE_INITIALIZED) {
                    recorder
                } else {
                    recorder.release()
                    null
                }
            } catch (_: Throwable) {
                null
            }
        }

        return null
    }

    @SuppressLint("PrivateApi", "DiscouragedPrivateApi", "BlockedPrivateApi")
    private fun prepareSystemContext(): Context? {
        return try {
            val atClass = Class.forName("android.app.ActivityThread")
            val ctor = atClass.getDeclaredConstructor().apply { isAccessible = true }
            val activityThread = ctor.newInstance()

            try {
                val currentField = atClass.getDeclaredField("sCurrentActivityThread")
                currentField.isAccessible = true
                currentField.set(null, activityThread)
            } catch (_: Throwable) {
            }

            try {
                val sysThreadField = atClass.getDeclaredField("mSystemThread")
                sysThreadField.isAccessible = true
                sysThreadField.setBoolean(activityThread, true)
            } catch (_: Throwable) {
            }

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                try {
                    val ccClass = Class.forName("android.app.ConfigurationController")
                    val atiClass = Class.forName("android.app.ActivityThreadInternal")
                    val ccCtor = ccClass.getDeclaredConstructor(atiClass).apply { isAccessible = true }
                    val controller = ccCtor.newInstance(activityThread)
                    val ccField = atClass.getDeclaredField("mConfigurationController")
                    ccField.isAccessible = true
                    ccField.set(activityThread, controller)
                } catch (_: Throwable) {
                }
            }

            val getSysCtx = atClass.getDeclaredMethod("getSystemContext")
            getSysCtx.invoke(activityThread) as? Context
        } catch (_: Throwable) {
            null
        }
    }

    private fun resolveBaseContext(): Context? {
        systemContext?.let { return it }
        return try {
            val atClass = Class.forName("android.app.ActivityThread")
            val method = atClass.getMethod("currentApplication")
            method.invoke(null) as? Context
        } catch (_: Throwable) {
            null
        }
    }

    private fun safeRelease(recorder: AudioRecord) {
        try {
            if (recorder.recordingState == AudioRecord.RECORDSTATE_RECORDING) {
                recorder.stop()
            }
        } catch (_: Exception) {
        }
        try {
            recorder.release()
        } catch (_: Exception) {
        }
    }

    private fun sourceName(source: Int): String = when (source) {
        MediaRecorder.AudioSource.VOICE_CALL -> "VOICE_CALL"
        MediaRecorder.AudioSource.VOICE_DOWNLINK -> "VOICE_DOWNLINK"
        MediaRecorder.AudioSource.VOICE_UPLINK -> "VOICE_UPLINK"
        MediaRecorder.AudioSource.VOICE_RECOGNITION -> "VOICE_RECOGNITION"
        MediaRecorder.AudioSource.MIC -> "MIC"
        else -> "SRC_$source"
    }

    private fun leBytesToShorts(bytes: ByteArray, length: Int): ShortArray {
        val count = length / 2
        val shorts = ShortArray(count)
        ByteBuffer.wrap(bytes, 0, count * 2)
            .order(ByteOrder.LITTLE_ENDIAN)
            .asShortBuffer()
            .get(shorts)
        return shorts
    }

    private fun shortsToLeBytes(shorts: ShortArray): ByteArray {
        val bytes = ByteArray(shorts.size * 2)
        ByteBuffer.wrap(bytes)
            .order(ByteOrder.LITTLE_ENDIAN)
            .asShortBuffer()
            .put(shorts)
        return bytes
    }

    private fun mixTracks(down: ShortArray, up: ShortArray, upCount: Int): ShortArray {
        val out = ShortArray(down.size)
        for (i in down.indices) {
            val d = down[i] / 32768.0f
            val u = if (i < upCount) up[i] / 32768.0f else 0.0f
            val sum = d + u
            val limited = if (abs(sum) > 0.90f) {
                val sign = if (sum >= 0f) 1f else -1f
                sign * (0.90f + 0.10f * tanh(((abs(sum) - 0.90f) / 0.10f).toDouble()).toFloat())
            } else {
                sum
            }
            out[i] = (limited * 32767.0f).toInt().coerceIn(-32768, 32767).toShort()
        }
        return out
    }

    private class ShellContext(base: Context?) : ContextWrapper(base) {
        override fun getApplicationContext(): Context = this
        override fun getPackageName(): String = if (Process.myUid() == 0) "root" else "com.android.shell"
        override fun getOpPackageName(): String = if (Process.myUid() == 0) "root" else "com.android.shell"
        override fun getAttributionTag(): String? = null

        @RequiresApi(Build.VERSION_CODES.S)
        override fun getAttributionSource(): AttributionSource {
            val uid = Process.myUid()
            val pkg = if (uid == 0) "root" else "com.android.shell"
            return AttributionSource.Builder(uid)
                .setPackageName(pkg)
                .build()
        }

        override fun getDeviceId(): Int = 0
    }

    private class ShortRingBuffer(private val capacity: Int) {
        private val data = ShortArray(capacity)
        private var readIdx = 0
        private var writeIdx = 0
        private var size = 0

        @Synchronized
        fun write(src: ShortArray, count: Int) {
            for (i in 0 until count) {
                data[writeIdx] = src[i]
                writeIdx = (writeIdx + 1) % capacity
                if (size == capacity) {
                    readIdx = (readIdx + 1) % capacity
                } else {
                    size++
                }
            }
        }

        @Synchronized
        fun read(dst: ShortArray, requested: Int): Int {
            val toRead = minOf(requested, size)
            for (i in 0 until toRead) {
                dst[i] = data[readIdx]
                readIdx = (readIdx + 1) % capacity
            }
            size -= toRead
            return toRead
        }
    }
}
