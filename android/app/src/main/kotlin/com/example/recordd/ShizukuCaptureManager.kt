package com.example.recordd

import android.app.Activity
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.IBinder
import android.os.ParcelFileDescriptor
import android.util.Log
import rikka.shizuku.Shizuku
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Client-side manager binding to [ShizukuShellCaptureService] under UID 2000 and
 * piping raw PCM audio into the shared [AutoGainProcessor] + [AacM4aWriter]/[WavFileWriter]
 * encoding pipeline.
 */
object ShizukuCaptureManager {

    private const val TAG = "RecorddShizuku"
    const val SHIZUKU_PACKAGE = "moe.shizuku.privileged.api"
    private const val SHIZUKU_DOWNLOAD_URL = "https://shizuku.rikka.app/download/"
    private const val SERVICE_TAG = "recordd_shell_audio_capture"
    private const val SERVICE_VERSION = 1

    private val lock = Any()
    private val resultLock = Any()
    private val stopRequested = AtomicBoolean(false)

    @Volatile
    private var service: IShellAudioCaptureService? = null

    @Volatile
    private var connectLatch: CountDownLatch? = null

    @Volatile
    private var boundArgs: Shizuku.UserServiceArgs? = null

    @Volatile
    private var readerThread: Thread? = null

    @Volatile
    private var activeReadFd: ParcelFileDescriptor? = null

    @Volatile
    private var lastResult: CaptureResult? = null

    @Volatile
    private var isCapturing: Boolean = false

    private val deathListenerRegistered = AtomicBoolean(false)

    private val binderDeadListener = Shizuku.OnBinderDeadListener {
        Log.w(TAG, "Shizuku binder died; clearing cached service reference")
        synchronized(lock) {
            service = null
            connectLatch?.countDown()
        }
    }

    private val serviceConnection = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName?, binder: IBinder?) {
            synchronized(lock) {
                service = if (binder != null && binder.pingBinder()) {
                    IShellAudioCaptureService.Stub.asInterface(binder)
                } else {
                    null
                }
                connectLatch?.countDown()
            }
            Log.i(TAG, "Shizuku shell capture UserService connected")
        }

        override fun onServiceDisconnected(name: ComponentName?) {
            synchronized(lock) {
                service = null
            }
            Log.w(TAG, "Shizuku shell capture UserService disconnected")
        }
    }

    fun isInstalled(context: Context): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                context.packageManager.getPackageInfo(
                    SHIZUKU_PACKAGE,
                    PackageManager.PackageInfoFlags.of(0)
                )
            } else {
                @Suppress("DEPRECATION")
                context.packageManager.getPackageInfo(SHIZUKU_PACKAGE, 0)
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    fun isBinderAlive(): Boolean {
        return try {
            Shizuku.pingBinder()
        } catch (_: Throwable) {
            false
        }
    }

    fun hasPermission(): Boolean {
        return try {
            isBinderAlive() &&
                !Shizuku.isPreV11() &&
                Shizuku.checkSelfPermission() == PackageManager.PERMISSION_GRANTED
        } catch (_: Throwable) {
            false
        }
    }

    fun isReady(context: Context): Boolean = isInstalled(context) && hasPermission()

    fun requestPermission(requestCode: Int): Boolean {
        if (!isBinderAlive() || Shizuku.isPreV11()) return false
        return try {
            if (Shizuku.checkSelfPermission() == PackageManager.PERMISSION_GRANTED) {
                true
            } else {
                Shizuku.requestPermission(requestCode)
                true
            }
        } catch (e: Throwable) {
            Log.w(TAG, "Failed to request Shizuku permission: ${e.message}")
            false
        }
    }

    fun openShizukuOrDownload(activity: Activity) {
        val launchIntent = activity.packageManager.getLaunchIntentForPackage(SHIZUKU_PACKAGE)
        if (launchIntent != null) {
            launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            activity.startActivity(launchIntent)
        } else {
            val viewIntent = Intent(Intent.ACTION_VIEW, Uri.parse(SHIZUKU_DOWNLOAD_URL)).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            activity.startActivity(viewIntent)
        }
    }

    fun ensureService(context: Context, timeoutMs: Long = 6_000L): IShellAudioCaptureService? {
        if (!hasPermission()) return null

        if (deathListenerRegistered.compareAndSet(false, true)) {
            try {
                Shizuku.addBinderDeadListener(binderDeadListener)
            } catch (_: Throwable) {
                deathListenerRegistered.set(false)
            }
        }

        val current = service
        if (current != null) {
            try {
                if (current.asBinder().pingBinder()) return current
            } catch (_: Throwable) {
                synchronized(lock) { service = null }
            }
        }

        val latch: CountDownLatch
        val shouldBind: Boolean
        var args: Shizuku.UserServiceArgs? = null
        synchronized(lock) {
            val recheck = service
            if (recheck != null) return recheck

            val existingLatch = connectLatch
            if (existingLatch != null) {
                latch = existingLatch
                shouldBind = false
            } else {
                latch = CountDownLatch(1)
                connectLatch = latch
                args = Shizuku.UserServiceArgs(
                    ComponentName(context.packageName, ShizukuShellCaptureService::class.java.name)
                )
                    .daemon(false)
                    .processNameSuffix("shell_audio")
                    .debuggable(BuildConfig.DEBUG)
                    .version(SERVICE_VERSION)
                    .tag(SERVICE_TAG)
                boundArgs = args
                shouldBind = true
            }
        }

        return try {
            if (shouldBind && args != null) {
                Shizuku.bindUserService(args, serviceConnection)
            }
            latch.await(timeoutMs, TimeUnit.MILLISECONDS)
            synchronized(lock) {
                if (shouldBind && connectLatch === latch) {
                    connectLatch = null
                }
                service
            }
        } catch (e: Throwable) {
            Log.w(TAG, "bindUserService failed: ${e.message}")
            synchronized(lock) {
                if (shouldBind && connectLatch === latch) {
                    connectLatch = null
                }
            }
            null
        }
    }

    fun unbind(remove: Boolean = true) {
        val args: Shizuku.UserServiceArgs?
        synchronized(lock) {
            args = boundArgs
            boundArgs = null
            service = null
        }
        if (args != null && isBinderAlive()) {
            try {
                Shizuku.unbindUserService(args, serviceConnection, remove)
            } catch (_: Throwable) {
            }
        }
    }

    fun startCapture(
        context: Context,
        config: CaptureConfig,
        listener: SmartCaptureListener,
    ): Boolean {
        if (isCapturing) return true
        val remote = ensureService(context) ?: run {
            Log.w(TAG, "Shizuku UserService unavailable; falling back")
            return false
        }

        val pipe = try {
            ParcelFileDescriptor.createPipe()
        } catch (e: Exception) {
            Log.w(TAG, "Failed to create pipe: ${e.message}")
            return false
        }
        val readFd = pipe[0]
        val writeFd = pipe[1]

        val sourcePreference = when (config.sourceMode) {
            "shizuku_dual" -> 1
            "voice_call" -> 2
            else -> 0
        }

        val response = try {
            remote.startCapture(writeFd, 16_000, sourcePreference)
        } catch (e: Throwable) {
            Log.w(TAG, "Remote startCapture failed: ${e.message}")
            try {
                readFd.close()
            } catch (_: Exception) {
            }
            return false
        } finally {
            // CRITICAL: Always close client's write end so EOF arrives when remote closes.
            try {
                writeFd.close()
            } catch (_: Exception) {
            }
        }

        if (response.isNullOrBlank() || response.startsWith("ERROR:")) {
            Log.w(TAG, "Shizuku capture rejected: $response")
            try {
                readFd.close()
            } catch (_: Exception) {
            }
            return false
        }

        // Format: "SHIZUKU:VOICE_CALL@16000" or "SHIZUKU:DOWNLINK+MIC@16000"
        val rawSource = response.substringBefore('@')
        val sourceLabel = rawSource.replace("SHIZUKU:", "SHIZUKU: ")
        val sampleRate = response.substringAfter('@', "16000").toIntOrNull()?.takeIf { it > 0 } ?: 16_000

        stopRequested.set(false)
        lastResult = null
        activeReadFd = readFd
        isCapturing = true

        listener.onStarted(sourceLabel, wasSilenced = false)

        readerThread = Thread({
            runReaderLoop(
                readFd = readFd,
                sourceLabel = sourceLabel,
                sampleRate = sampleRate,
                config = config,
                listener = listener,
            )
        }, "RecorddShizukuReader").apply {
            priority = Thread.MAX_PRIORITY - 1
            start()
        }

        return true
    }

    fun stopCapture(): CaptureResult? {
        if (!isCapturing && readerThread == null) {
            return synchronized(resultLock) {
                val res = lastResult
                lastResult = null
                res
            }
        }
        stopRequested.set(true)

        try {
            service?.stopCapture()
        } catch (_: Throwable) {
        }

        val thread = readerThread
        try {
            thread?.join(4_000)
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
        }

        if (thread?.isAlive == true) {
            try {
                activeReadFd?.close()
            } catch (_: Exception) {
            }
            try {
                thread.join(500)
            } catch (_: InterruptedException) {
                Thread.currentThread().interrupt()
            }
        }

        readerThread = null
        activeReadFd = null
        isCapturing = false
        return synchronized(resultLock) {
            val res = lastResult
            lastResult = null
            res
        }
    }

    private fun runReaderLoop(
        readFd: ParcelFileDescriptor,
        sourceLabel: String,
        sampleRate: Int,
        config: CaptureConfig,
        listener: SmartCaptureListener,
    ) {
        val m4aPath = "${config.outputBasePathWithoutExt}.m4a"
        val wavPath = "${config.outputBasePathWithoutExt}.wav"
        var outputPath = m4aPath
        var totalSamples = 0L
        var peakRms = 0f

        val dsp = AutoGainProcessor(
            enabled = config.autoGainEnabled,
            maxGain = config.gainLevel.coerceIn(1.0f, 6.0f),
        )

        var writer: AudioFileWriter? = null
        var unexpectedReason: String? = null
        val input = ParcelFileDescriptor.AutoCloseInputStream(readFd)

        try {
            writer = try {
                AacM4aWriter(m4aPath, sampleRate, DEFAULT_AAC_BIT_RATE)
            } catch (e: Exception) {
                Log.w(TAG, "AAC encoder unavailable (${e.message}); falling back to WAV")
                try {
                    File(m4aPath).delete()
                } catch (_: Exception) {
                }
                outputPath = wavPath
                WavFileWriter(wavPath, sampleRate)
            }

            val buffer = ByteArray(maxOf(sampleRate / 10, 1600) * 2)
            var hasCarry = false
            var carryByte: Byte = 0
            while (true) {
                val startOffset = if (hasCarry) {
                    buffer[0] = carryByte
                    1
                } else {
                    0
                }
                val read = input.read(buffer, startOffset, buffer.size - startOffset)
                if (read < 0) break
                val totalBytes = startOffset + read
                if (totalBytes == 0) continue
                if (totalBytes == 1) {
                    carryByte = buffer[0]
                    hasCarry = true
                    continue
                }
                val evenBytes = totalBytes - (totalBytes % 2)
                if (totalBytes % 2 == 1) {
                    carryByte = buffer[totalBytes - 1]
                    hasCarry = true
                } else {
                    hasCarry = false
                }
                val samples = bytesToShorts(buffer, evenBytes)
                val rms = dsp.process(samples)
                if (rms > peakRms) peakRms = rms
                writer.write(shortsToBytes(samples))
                totalSamples += samples.size
            }
            if (!stopRequested.get()) {
                unexpectedReason = if (totalSamples == 0L) {
                    "Shizuku audio stream ended unexpectedly."
                } else {
                    "Shizuku stopped mid-call; saved partial recording."
                }
            }
        } catch (e: Exception) {
            if (!stopRequested.get()) {
                Log.e(TAG, "Shizuku reader loop failed: ${e.message}", e)
                unexpectedReason = "Shizuku recording interrupted: ${e.message ?: "unknown error"}"
            }
        } finally {
            try {
                writer?.close()
            } catch (e: Exception) {
                Log.w(TAG, "Error finalizing writer: ${e.message}")
            }
            try {
                input.close()
            } catch (_: Exception) {
            }
            isCapturing = false
        }

        val durationMs = if (sampleRate > 0) (totalSamples * 1000L) / sampleRate else 0L
        val file = File(outputPath)
        val completedResult: CaptureResult? = if (file.exists() && file.length() > 0L && totalSamples > 0L) {
            CaptureResult(
                filePath = outputPath,
                durationMs = durationMs,
                audioSourceName = sourceLabel,
                wasSilenced = false,
                peakRms = peakRms,
            ).also {
                Log.i(
                    TAG,
                    "Finished Shizuku recording: $outputPath (${durationMs}ms, source=$sourceLabel, peakRms=$peakRms)"
                )
            }
        } else {
            if (file.exists()) {
                try {
                    file.delete()
                } catch (_: Exception) {
                }
            }
            null
        }

        val reason = unexpectedReason
        val deliverUnexpected = synchronized(resultLock) {
            if (reason != null && !stopRequested.get()) {
                lastResult = null
                true
            } else {
                lastResult = completedResult
                false
            }
        }
        if (deliverUnexpected && reason != null) {
            listener.onUnexpectedStop(completedResult, reason)
        }
    }
}
