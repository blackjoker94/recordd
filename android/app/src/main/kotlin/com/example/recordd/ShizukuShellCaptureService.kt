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
import android.os.ParcelFileDescriptor
import android.os.Process
import android.util.Log
import androidx.annotation.Keep
import androidx.annotation.RequiresApi
import java.io.IOException
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.abs
import kotlin.math.tanh
import kotlin.system.exitProcess

/**
 * Privileged Shizuku UserService executed under ADB shell (UID 2000) or root (UID 0).
 *
 * Uses a `com.android.shell` AttributionSource (same pattern as scrcpy / cally /
 * ShizuCallRecorder) so AudioFlinger honors `CAPTURE_AUDIO_OUTPUT` and allows direct
 * digital capture of `VOICE_CALL`, `VOICE_DOWNLINK`, and `VOICE_UPLINK` without root.
 *
 * Raw 16-bit mono LE PCM is streamed over the caller-provided [ParcelFileDescriptor]
 * pipe; this privileged process never writes files to disk.
 */
@Keep
class ShizukuShellCaptureService @Keep constructor(
    private val baseContext: Context?,
) : IShellAudioCaptureService.Stub() {

    @Keep
    constructor() : this(null)

    companion object {
        private const val TAG = "RecorddShellCap"

        private const val PREF_AUTO = 0
        private const val PREF_DUAL_FIRST = 1
        private const val PREF_VOICE_CALL_FIRST = 2

        private const val PROBE_READ_BYTES = 1600 // ~50ms at 16 kHz mono 16-bit
    }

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

    override fun destroy() {
        stopCapture()
        exitProcess(0)
    }

    override fun getUid(): Int = Process.myUid()

    override fun hasCaptureAudioOutputPermission(): Boolean {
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

    override fun isCapturing(): Boolean = capturing

    override fun getActiveSourceDescription(): String = activeDescription

    override fun stopCapture() {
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

    override fun startCapture(
        writeFd: ParcelFileDescriptor?,
        preferredSampleRate: Int,
        sourcePreference: Int,
    ): String {
        if (writeFd == null) {
            return "ERROR:Null pipe descriptor"
        }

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
                    val result = tryStartSingle(strategy.source, candidateRates, writeFd)
                    if (result != null) return result
                }
                is CaptureStrategy.Dual -> {
                    val result = tryStartDual(strategy.downlinkSource, strategy.uplinkSource, candidateRates, writeFd)
                    if (result != null) return result
                }
            }
        }

        try {
            writeFd.close()
        } catch (_: Exception) {
        }
        return "ERROR:No privileged telephony source initialized"
    }

    private sealed class CaptureStrategy {
        data class Single(val source: Int) : CaptureStrategy()
        data class Dual(val downlinkSource: Int, val uplinkSource: Int) : CaptureStrategy()
    }

    private fun tryStartSingle(
        source: Int,
        candidateRates: List<Int>,
        writeFd: ParcelFileDescriptor,
    ): String? {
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

                val desc = "SHIZUKU:${sourceName(source)}@$rate"
                activeDescription = desc
                capturing = true
                Log.i(TAG, "Started privileged capture: $desc (uid=${Process.myUid()})")

                val output = ParcelFileDescriptor.AutoCloseOutputStream(writeFd)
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
                    } catch (e: IOException) {
                        Log.d(TAG, "Pipe closed on $desc: ${e.message}")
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
                            output.close()
                        } catch (_: Exception) {
                        }
                        capturing = false
                    }
                }, "RecorddShellSingle").apply {
                    priority = Thread.MAX_PRIORITY - 1
                    start()
                }

                return desc
            } catch (e: Throwable) {
                Log.w(TAG, "Single source ${sourceName(source)}@$rate failed: ${e.message}")
                safeRelease(recorder)
            }
        }
        return null
    }

    private fun tryStartDual(
        downlinkSource: Int,
        uplinkSource: Int,
        candidateRates: List<Int>,
        writeFd: ParcelFileDescriptor,
    ): String? {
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

                // Probe downlink first so we fail fast before opening uplink candidates.
                val downProbe = ByteArray(PROBE_READ_BYTES)
                val downProbeRead = readWithRetry(downRec, downProbe)
                if (downProbeRead <= 0) {
                    safeRelease(downRec)
                    continue
                }

                // If explicit VOICE_UPLINK fails on an OEM (e.g. Samsung), immediately
                // try pairing the working downlink with VOICE_RECOGNITION or MIC.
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

                val desc = "SHIZUKU:DOWNLINK+${sourceName(chosenUpSource)}@$rate"
                activeDescription = desc
                capturing = true
                Log.i(TAG, "Started dual-track privileged capture: $desc (uid=${Process.myUid()})")

                val ringBuffer = ShortRingBuffer(maxOf(rate / 4, 2_000))
                if (upProbeRead > 1) {
                    val samples = leBytesToShorts(upProbe, upProbeRead - (upProbeRead % 2))
                    ringBuffer.write(samples, samples.size)
                }

                val output = ParcelFileDescriptor.AutoCloseOutputStream(writeFd)
                val chunkBytes = maxOf(rate / 20, 800) * 2 // ~50ms chunks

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
                }, "RecorddShellUplink").apply {
                    priority = Thread.MAX_PRIORITY - 1
                    start()
                }

                primaryThread = Thread({
                    val downBuf = ByteArray(chunkBytes)
                    val upChunk = ShortArray(chunkBytes / 2)
                    try {
                        // Mix preserved probe frames first.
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
                    } catch (e: IOException) {
                        Log.d(TAG, "Dual pipe closed on $desc: ${e.message}")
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
                            output.close()
                        } catch (_: Exception) {
                        }
                        capturing = false
                    }
                }, "RecorddShellDownlink").apply {
                    priority = Thread.MAX_PRIORITY - 1
                    start()
                }

                return desc
            } catch (e: Throwable) {
                Log.w(TAG, "Dual source at $rate failed: ${e.message}")
                safeRelease(downRec)
                upRec?.let { safeRelease(it) }
            }
        }
        return null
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
                // Fall through to public setAudioSource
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

    private fun resolveBaseContext(): Context? {
        if (baseContext != null) return baseContext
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

    /**
     * Minimal Context wrapper attributing AudioRecord requests to `com.android.shell`
     * so AudioFlinger recognizes the UID-2000 shell process's CAPTURE_AUDIO_OUTPUT grant.
     */
    private class ShellContext(base: Context?) : ContextWrapper(base) {
        override fun getPackageName(): String = "com.android.shell"
        override fun getOpPackageName(): String = "com.android.shell"
        override fun getAttributionTag(): String? = null

        @RequiresApi(Build.VERSION_CODES.S)
        override fun getAttributionSource(): AttributionSource {
            return AttributionSource.Builder(Process.myUid())
                .setPackageName("com.android.shell")
                .build()
        }
    }

    /**
     * Bounded thread-safe ring buffer decoupling uplink capture reads from downlink writes.
     */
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
                    // Drop oldest sample on overflow to keep tracks low-latency.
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
