package com.example.recordd

import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import java.io.BufferedInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.InputStream
import java.net.InetSocketAddress
import java.net.Socket
import java.security.SecureRandom
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Client-side manager for Recordd's built-in Wireless Debugging UID-2000
 * audio daemon ([ShellAudioDaemon]). Handles launching, health pings,
 * authenticated loopback TCP capture streaming, and clean shutdown.
 */
object WirelessAudioEngineManager {

    private const val TAG = "RecorddWireless"
    private const val LOOPBACK_HOST = "127.0.0.1"
    private const val MAX_HEADER_BYTES = 512
    private val SAFE_PATH_REGEX = Regex("^[A-Za-z0-9._/@+-]+$")

    sealed class StartDaemonOutcome {
        data class Started(val alreadyRunning: Boolean) : StartDaemonOutcome()
        data object PairingRequired : StartDaemonOutcome()
        data object WirelessDebuggingOff : StartDaemonOutcome()
        data class Failed(val reason: String) : StartDaemonOutcome()
    }

    private val startLock = Any()
    private val resultLock = Any()
    private val stopRequested = AtomicBoolean(false)

    @Volatile
    private var readerThread: Thread? = null

    @Volatile
    private var activeCaptureSocket: Socket? = null

    @Volatile
    private var activePort: Int = -1

    @Volatile
    private var activeToken: String? = null

    @Volatile
    private var lastResult: CaptureResult? = null

    @Volatile
    private var isCapturing: Boolean = false

    @Volatile
    var lastKnownAlive: Boolean = false
        private set

    @Volatile
    var onStatusChanged: ((Map<String, Any?>) -> Unit)? = null

    fun isWirelessDebuggingSupported(): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.R

    fun isPaired(context: Context): Boolean =
        RecorderPreferences(context).isWirelessPaired

    fun notifyStatusChanged(context: Context, message: String? = null) {
        val payload = mapOf(
            "type" to "wireless_status",
            "isSupported" to isWirelessDebuggingSupported(),
            "isPaired" to isPaired(context),
            "isPairingActive" to WirelessPairingService.isRunning,
            "isRunning" to lastKnownAlive,
            "message" to message,
        )
        onStatusChanged?.invoke(payload)
    }

    /**
     * Pings the running UID-2000 daemon over loopback TCP.
     * MUST be called off the main thread.
     */
    fun isDaemonAlive(context: Context): Boolean {
        val prefs = RecorderPreferences(context)
        val port = prefs.daemonPort
        val token = prefs.daemonToken
        if (port !in 1..65535 || token.isNullOrBlank()) {
            lastKnownAlive = false
            return false
        }

        val reply = sendControlCommand(port, token, "PING", timeoutMs = 400)
        val alive = reply != null &&
            reply.startsWith("OK PONG") &&
            reply.contains("capture=true")
        lastKnownAlive = alive
        return alive
    }

    /**
     * Starts (or reuses) the UID-2000 [ShellAudioDaemon] via loopback ADB.
     * MUST be called off the main thread.
     */
    fun startDaemon(context: Context, manualPort: Int? = null): StartDaemonOutcome {
        if (!isWirelessDebuggingSupported()) {
            return StartDaemonOutcome.Failed("Wireless Debugging requires Android 11 or newer.")
        }

        synchronized(startLock) {
            if (isDaemonAlive(context)) {
                notifyStatusChanged(context)
                return StartDaemonOutcome.Started(alreadyRunning = true)
            }

            val prefs = RecorderPreferences(context)
            val token = generateTokenHex()
            val rawSourceDir = context.applicationInfo.sourceDir ?: ""
            val safeSourceDir = if (SAFE_PATH_REGEX.matches(rawSourceDir)) rawSourceDir else ""
            val pkgName = context.packageName
            val script = buildLaunchScript(
                token = token,
                fallbackApkPath = safeSourceDir,
                packageName = pkgName,
            )

            return when (
                val exec = RecorddAdbManager.connectAndRunShell(
                    context = context,
                    script = script,
                    manualPort = manualPort,
                )
            ) {
                is RecorddAdbManager.ShellExecResult.PairingRequired -> {
                    lastKnownAlive = false
                    notifyStatusChanged(context)
                    StartDaemonOutcome.PairingRequired
                }
                is RecorddAdbManager.ShellExecResult.WirelessDebuggingOff -> {
                    lastKnownAlive = false
                    notifyStatusChanged(context)
                    StartDaemonOutcome.WirelessDebuggingOff
                }
                is RecorddAdbManager.ShellExecResult.Error -> {
                    lastKnownAlive = false
                    notifyStatusChanged(context)
                    StartDaemonOutcome.Failed(exec.message)
                }
                is RecorddAdbManager.ShellExecResult.Output -> {
                    val readyLine = exec.stdout
                        .lineSequence()
                        .map { it.trim() }
                        .firstOrNull { it.startsWith("RECORDD_READY:") }

                    if (readyLine == null) {
                        val errLine = exec.stdout
                            .lineSequence()
                            .map { it.trim() }
                            .firstOrNull { it.startsWith("RECORDD_ERROR:") }
                            ?: "Daemon did not report readiness."
                        lastKnownAlive = false
                        notifyStatusChanged(context)
                        StartDaemonOutcome.Failed(errLine.removePrefix("RECORDD_ERROR:").trim())
                    } else {
                        val parts = readyLine.split(':')
                        val port = parts.getOrNull(1)?.toIntOrNull() ?: -1
                        if (port !in 1..65535) {
                            lastKnownAlive = false
                            notifyStatusChanged(context)
                            return StartDaemonOutcome.Failed("Daemon reported invalid port.")
                        }

                        prefs.daemonPort = port
                        prefs.daemonToken = token
                        prefs.isWirelessPaired = true

                        val alive = isDaemonAlive(context)
                        if (alive && WirelessPairingService.isRunning) {
                            try {
                                context.startService(
                                    Intent(context, WirelessPairingService::class.java)
                                        .setAction(WirelessPairingService.ACTION_STOP_PAIRING)
                                )
                            } catch (_: Exception) {
                            }
                        }
                        notifyStatusChanged(context)
                        if (alive) {
                            Log.i(TAG, "Built-in digital audio daemon active on loopback port $port")
                            StartDaemonOutcome.Started(alreadyRunning = false)
                        } else {
                            StartDaemonOutcome.Failed("Daemon started but failed health check.")
                        }
                    }
                }
            }
        }
    }

    /**
     * Stops the running UID-2000 daemon cleanly and clears saved credentials.
     * MUST be called off the main thread.
     */
    fun stopDaemon(context: Context) {
        val prefs = RecorderPreferences(context)
        val port = prefs.daemonPort
        val token = prefs.daemonToken
        if (port in 1..65535 && !token.isNullOrBlank()) {
            sendControlCommand(port, token, "SHUTDOWN", timeoutMs = 800)
        }
        prefs.daemonPort = -1
        prefs.daemonToken = null
        lastKnownAlive = false
        notifyStatusChanged(context)
    }

    fun startCapture(
        context: Context,
        config: CaptureConfig,
        listener: SmartCaptureListener,
    ): Boolean {
        if (isCapturing) return true
        val prefs = RecorderPreferences(context)
        val port = prefs.daemonPort
        val token = prefs.daemonToken
        if (port !in 1..65535 || token.isNullOrBlank()) {
            return false
        }

        val sourcePreference = when (config.sourceMode) {
            "digital_dual", "shizuku_dual" -> 1
            "voice_call" -> 2
            else -> 0
        }

        val socket = Socket()
        try {
            socket.connect(InetSocketAddress(LOOPBACK_HOST, port), 2_000)
            socket.soTimeout = 5_000
            socket.tcpNoDelay = true

            val output = socket.getOutputStream()
            output.write("$token START 16000 $sourcePreference\n".toByteArray(Charsets.UTF_8))
            output.flush()

            // CRITICAL: Read header byte-by-byte from the SAME BufferedInputStream used
            // for PCM streaming so zero PCM bytes are lost or misaligned.
            val input = BufferedInputStream(socket.getInputStream(), 16_384)
            val headerLine = readLineBounded(input, MAX_HEADER_BYTES)
            if (headerLine.isNullOrBlank() || !headerLine.startsWith("OK ")) {
                Log.w(TAG, "Digital daemon capture rejected: $headerLine")
                safeClose(socket)
                if (headerLine == null) {
                    lastKnownAlive = false
                }
                return false
            }

            // Format: "OK DIGITAL:VOICE_CALL@16000" or "OK DIGITAL:DOWNLINK+MIC@16000"
            val payload = headerLine.removePrefix("OK ").trim()
            val rawSource = payload.substringBefore('@')
            val sourceLabel = rawSource.replace("DIGITAL:", "DIGITAL: ")
            val sampleRate = payload.substringAfter('@', "16000").toIntOrNull()?.takeIf { it > 0 } ?: 16_000

            socket.soTimeout = 0
            stopRequested.set(false)
            lastResult = null
            activeCaptureSocket = socket
            activePort = port
            activeToken = token
            isCapturing = true
            lastKnownAlive = true

            listener.onStarted(sourceLabel, wasSilenced = false)

            readerThread = Thread({
                runReaderLoop(
                    socket = socket,
                    input = input,
                    sourceLabel = sourceLabel,
                    sampleRate = sampleRate,
                    config = config,
                    listener = listener,
                )
            }, "RecorddWirelessReader").apply {
                priority = Thread.MAX_PRIORITY - 1
                start()
            }
            return true
        } catch (e: Exception) {
            Log.w(TAG, "Failed to start digital daemon capture: ${e.message}")
            safeClose(socket)
            lastKnownAlive = false
            return false
        }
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

        val port = activePort
        val token = activeToken
        if (port in 1..65535 && !token.isNullOrBlank()) {
            sendControlCommand(port, token, "STOP", timeoutMs = 500)
        }

        val thread = readerThread
        try {
            thread?.join(4_000)
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
        }

        if (thread?.isAlive == true) {
            activeCaptureSocket?.let { safeClose(it) }
            try {
                thread.join(500)
            } catch (_: InterruptedException) {
                Thread.currentThread().interrupt()
            }
        }

        readerThread = null
        activeCaptureSocket = null
        activePort = -1
        activeToken = null
        isCapturing = false
        return synchronized(resultLock) {
            val res = lastResult
            lastResult = null
            res
        }
    }

    /**
     * Non-blocking socket close for `RecordingService.onDestroy()` safety on main thread.
     */
    fun abortCaptureSocketOnly() {
        stopRequested.set(true)
        activeCaptureSocket?.let { safeClose(it) }
        activeCaptureSocket = null
        isCapturing = false
    }

    private fun runReaderLoop(
        socket: Socket,
        input: BufferedInputStream,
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
                    "Digital audio stream ended unexpectedly."
                } else {
                    "Digital engine stopped mid-call; saved partial recording."
                }
            }
        } catch (e: Exception) {
            if (!stopRequested.get()) {
                Log.e(TAG, "Digital reader loop failed: ${e.message}", e)
                unexpectedReason = "Digital recording interrupted: ${e.message ?: "unknown error"}"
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
            safeClose(socket)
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
                    "Finished digital recording: $outputPath (${durationMs}ms, source=$sourceLabel, peakRms=$peakRms)"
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

    private fun sendControlCommand(
        port: Int,
        token: String,
        command: String,
        timeoutMs: Int,
    ): String? {
        val socket = Socket()
        return try {
            socket.connect(InetSocketAddress(LOOPBACK_HOST, port), timeoutMs)
            socket.soTimeout = timeoutMs
            socket.tcpNoDelay = true
            val out = socket.getOutputStream()
            out.write("$token $command\n".toByteArray(Charsets.UTF_8))
            out.flush()
            readLineBounded(socket.getInputStream(), MAX_HEADER_BYTES)
        } catch (_: Exception) {
            null
        } finally {
            safeClose(socket)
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

    private fun safeClose(socket: Socket) {
        try {
            socket.close()
        } catch (_: Exception) {
        }
    }

    private fun generateTokenHex(): String {
        val bytes = ByteArray(32)
        SecureRandom().nextBytes(bytes)
        val sb = StringBuilder(64)
        for (b in bytes) {
            val v = b.toInt() and 0xFF
            sb.append("0123456789abcdef"[v ushr 4])
            sb.append("0123456789abcdef"[v and 0x0F])
        }
        return sb.toString()
    }

    private fun buildLaunchScript(
        token: String,
        fallbackApkPath: String,
        packageName: String,
    ): String {
        return """
umask 077
if [ -f /data/local/tmp/.recordd_pid ]; then
  OLD_PID=${'$'}(cat /data/local/tmp/.recordd_pid 2>/dev/null | tr -d '\r\n')
  if [ -n "${'$'}OLD_PID" ] && grep -q "recordd" "/proc/${'$'}OLD_PID/cmdline" 2>/dev/null; then
    kill "${'$'}OLD_PID" 2>/dev/null || true
    sleep 0.1 2>/dev/null || true
    kill -9 "${'$'}OLD_PID" 2>/dev/null || true
  fi
  rm -f /data/local/tmp/.recordd_pid
fi
rm -f /data/local/tmp/.recordd_port /data/local/tmp/.recordd_port.tmp /data/local/tmp/.recordd_token /data/local/tmp/.recordd_daemon.log
printf '%s\n' '$token' > /data/local/tmp/.recordd_token
chmod 600 /data/local/tmp/.recordd_token
APK='$fallbackApkPath'
if [ -z "${'$'}APK" ] || [ ! -r "${'$'}APK" ]; then
  APK_LIST=${'$'}(pm path $packageName 2>/dev/null | cut -d: -f2 | tr -d '\r')
  APK=${'$'}(printf '%s\n' "${'$'}APK_LIST" | grep 'base\.apk$' | head -n 1)
  if [ -z "${'$'}APK" ]; then
    APK=${'$'}(printf '%s\n' "${'$'}APK_LIST" | head -n 1)
  fi
fi
if [ -z "${'$'}APK" ]; then
  echo 'RECORDD_ERROR:APK_NOT_FOUND'
  exit 1
fi
export CLASSPATH="${'$'}APK"
if command -v setsid >/dev/null 2>&1; then
  setsid app_process /system/bin --nice-name=recordd_audio_daemon com.example.recordd.ShellAudioDaemon </dev/null >/data/local/tmp/.recordd_daemon.log 2>&1 &
else
  nohup app_process /system/bin --nice-name=recordd_audio_daemon com.example.recordd.ShellAudioDaemon </dev/null >/data/local/tmp/.recordd_daemon.log 2>&1 &
fi
i=0
while [ ${'$'}i -lt 50 ]; do
  if [ -s /data/local/tmp/.recordd_port ]; then
    PORT=${'$'}(cat /data/local/tmp/.recordd_port 2>/dev/null | tr -d '\r\n')
    PID=${'$'}(cat /data/local/tmp/.recordd_pid 2>/dev/null | tr -d '\r\n')
    rm -f /data/local/tmp/.recordd_port
    echo "RECORDD_READY:${'$'}PORT:${'$'}PID"
    exit 0
  fi
  sleep 0.1 2>/dev/null || { sleep 1; i=${'$'}((i + 9)); }
  i=${'$'}((i + 1))
done
echo 'RECORDD_ERROR:DAEMON_TIMEOUT'
cat /data/local/tmp/.recordd_daemon.log 2>/dev/null | tail -n 10
exit 1
""".trimIndent() + "\n"
    }
}
