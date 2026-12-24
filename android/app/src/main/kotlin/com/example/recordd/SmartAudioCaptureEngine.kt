package com.example.recordd

import android.annotation.SuppressLint
import android.content.Context
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioRecordingConfiguration
import android.media.MediaRecorder
import android.os.Build
import android.util.Log
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.atomic.AtomicBoolean

data class CaptureConfig(
    val outputBasePathWithoutExt: String,
    val sourceMode: String,
    val accessibilityActive: Boolean,
    val autoGainEnabled: Boolean,
    val gainLevel: Float,
)

data class CaptureResult(
    val filePath: String,
    val durationMs: Long,
    val audioSourceName: String,
    val wasSilenced: Boolean,
    val peakRms: Float,
)

interface SmartCaptureListener {
    fun onStarted(audioSourceName: String, wasSilenced: Boolean)
    fun onSilenceStateChanged(isSilenced: Boolean)
    fun onError(message: String)
    fun onUnexpectedStop(result: CaptureResult?, reason: String)
}

/**
 * Probing, silence-aware AudioRecord engine with real-time Auto-AGC + soft limiter,
 * AAC (.m4a) encoding via MediaCodec/MediaMuxer, and automatic PCM WAV fallback.
 *
 * Intentionally does NOT attach AcousticEchoCanceler or NoiseSuppressor because
 * those DSP effects actively cancel the remote party's voice.
 */
class SmartAudioCaptureEngine(
    context: Context,
    private val listener: SmartCaptureListener,
) {
    companion object {
        private const val TAG = "RecorddEngine"
        private const val PREFERRED_SAMPLE_RATE = 16_000
        private const val FALLBACK_SAMPLE_RATE = 44_100
        private const val PROBE_DURATION_MS = 500
    }

    private val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val stopRequested = AtomicBoolean(false)
    private val resultLock = Any()
    private var captureThread: Thread? = null

    @Volatile
    private var activeRecorder: AudioRecord? = null

    @Volatile
    var isCapturing: Boolean = false
        private set

    @Volatile
    private var lastResult: CaptureResult? = null

    @Volatile
    private var currentSourceName: String = "NONE"

    @Volatile
    private var currentWasSilenced: Boolean = false

    @Volatile
    private var activeSessionId: Int = -1

    private var recordingCallback: AudioManager.AudioRecordingCallback? = null

    fun start(config: CaptureConfig): Boolean {
        if (isCapturing) return true
        stopRequested.set(false)
        lastResult = null
        currentWasSilenced = false

        val sampleRate = pickSampleRate()
        val minBufBytes = AudioRecord.getMinBufferSize(
            sampleRate,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        )
        if (minBufBytes <= 0) {
            listener.onError("AudioRecord is not supported on this device.")
            return false
        }
        val readChunkBytes = (minBufBytes * 2).coerceAtLeast(3200)

        val candidates = resolveCandidateSources(config.sourceMode, config.accessibilityActive)
        val probe = probeBestSource(candidates, sampleRate, readChunkBytes)
        if (probe == null) {
            listener.onError("All audio sources failed to initialize.")
            return false
        }

        val (recorder, sourceId, probeBytes, initialSilenced) = probe
        if (stopRequested.get()) {
            safeReleaseRecorder(recorder)
            return false
        }
        val sourceName = audioSourceToName(sourceId)
        currentSourceName = sourceName
        currentWasSilenced = initialSilenced
        activeSessionId = recorder.audioSessionId
        activeRecorder = recorder
        isCapturing = true

        registerSilenceCallback()
        listener.onStarted(sourceName, initialSilenced)
        if (initialSilenced) {
            listener.onSilenceStateChanged(true)
        }

        captureThread = Thread({
            runCaptureLoop(
                recorder = recorder,
                sourceName = sourceName,
                sampleRate = sampleRate,
                chunkBytes = readChunkBytes,
                probeBytes = probeBytes,
                config = config,
            )
        }, "RecorddCaptureThread").apply {
            priority = Thread.MAX_PRIORITY - 1
            start()
        }

        return true
    }

    fun stop(): CaptureResult? {
        stopRequested.set(true)
        try {
            activeRecorder?.stop()
        } catch (_: Exception) {
        }
        if (!isCapturing && captureThread == null) {
            return synchronized(resultLock) {
                val res = lastResult
                lastResult = null
                res
            }
        }
        try {
            captureThread?.join(4_000)
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
        }
        captureThread = null
        unregisterSilenceCallback()
        isCapturing = false
        return synchronized(resultLock) {
            val res = lastResult
            lastResult = null
            res
        }
    }

    private data class ProbeOutcome(
        val recorder: AudioRecord,
        val sourceId: Int,
        val probeBytes: ByteArray,
        val isSilenced: Boolean,
    )

    @SuppressLint("MissingPermission")
    private fun probeBestSource(
        candidates: List<Int>,
        sampleRate: Int,
        bufferBytes: Int,
    ): ProbeOutcome? {
        val probeTargetBytes = (sampleRate * 2 * PROBE_DURATION_MS) / 1000
        var fallbackCandidate: ProbeOutcome? = null

        for ((index, source) in candidates.withIndex()) {
            if (stopRequested.get()) break
            var recorder: AudioRecord? = null
            try {
                Log.d(TAG, "Probing AudioSource=${audioSourceToName(source)} ($source)")
                recorder = AudioRecord(
                    source,
                    sampleRate,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    bufferBytes.coerceAtLeast(sampleRate)
                )
                if (recorder.state != AudioRecord.STATE_INITIALIZED) {
                    recorder.release()
                    continue
                }

                recorder.startRecording()
                if (recorder.recordingState != AudioRecord.RECORDSTATE_RECORDING) {
                    recorder.stop()
                    recorder.release()
                    continue
                }

                val probeStream = ByteArrayOutputStream(probeTargetBytes)
                val temp = ByteArray(bufferBytes)
                val deadline = System.currentTimeMillis() + PROBE_DURATION_MS + 300
                while (probeStream.size() < probeTargetBytes &&
                    System.currentTimeMillis() < deadline &&
                    !stopRequested.get()
                ) {
                    val read = recorder.read(temp, 0, temp.size)
                    if (read > 0) {
                        probeStream.write(temp, 0, read)
                    } else if (read < 0) {
                        break
                    }
                }

                if (stopRequested.get()) {
                    safeReleaseRecorder(recorder)
                    fallbackCandidate?.let { safeReleaseRecorder(it.recorder) }
                    return null
                }

                val silenced = isSessionSilenced(recorder.audioSessionId)
                Log.i(
                    TAG,
                    "Probe result: source=${audioSourceToName(source)}, " +
                        "bytes=${probeStream.size()}, isClientSilenced=$silenced"
                )

                val outcome = ProbeOutcome(
                    recorder = recorder,
                    sourceId = source,
                    probeBytes = probeStream.toByteArray(),
                    isSilenced = silenced
                )

                if (!silenced || index == candidates.lastIndex) {
                    // Clean up any earlier silenced fallback before returning this one.
                    fallbackCandidate?.let { safeReleaseRecorder(it.recorder) }
                    return outcome
                }

                // Keep first initialized source as fallback if every source is silenced.
                if (fallbackCandidate == null) {
                    fallbackCandidate = outcome
                } else {
                    safeReleaseRecorder(recorder)
                }
            } catch (e: Exception) {
                Log.w(TAG, "AudioSource=${audioSourceToName(source)} failed: ${e.message}")
                recorder?.let { safeReleaseRecorder(it) }
            }
        }
        return fallbackCandidate
    }

    private fun runCaptureLoop(
        recorder: AudioRecord,
        sourceName: String,
        sampleRate: Int,
        chunkBytes: Int,
        probeBytes: ByteArray,
        config: CaptureConfig,
    ) {
        val m4aPath = "${config.outputBasePathWithoutExt}.m4a"
        val wavPath = "${config.outputBasePathWithoutExt}.wav"
        var totalSamples = 0L
        var peakRms = 0f
        var outputPath = m4aPath

        val dsp = AutoGainProcessor(
            enabled = config.autoGainEnabled,
            maxGain = config.gainLevel.coerceIn(1.0f, 6.0f)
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

            // Write preserved probe buffer first so we don't drop the first 500ms of speech.
            if (probeBytes.isNotEmpty()) {
                val evenProbe = probeBytes.size - (probeBytes.size % 2)
                if (evenProbe > 0) {
                    val samples = bytesToShorts(probeBytes, evenProbe)
                    val rms = dsp.process(samples)
                    if (rms > peakRms) peakRms = rms
                    writer.write(shortsToBytes(samples))
                    totalSamples += samples.size
                }
            }

            val rawBuffer = ByteArray(chunkBytes)
            while (!stopRequested.get()) {
                val read = recorder.read(rawBuffer, 0, rawBuffer.size)
                if (read > 1) {
                    val evenRead = read - (read % 2)
                    val samples = bytesToShorts(rawBuffer, evenRead)
                    val rms = dsp.process(samples)
                    if (rms > peakRms) peakRms = rms
                    writer.write(shortsToBytes(samples))
                    totalSamples += samples.size
                } else if (read < 0) {
                    Log.w(TAG, "AudioRecord.read returned error code $read")
                    if (!stopRequested.get()) {
                        unexpectedReason = "Audio capture stopped unexpectedly (error $read)."
                    }
                    break
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "Capture loop failed: ${e.message}", e)
            if (!stopRequested.get()) {
                unexpectedReason = "Recording interrupted: ${e.message ?: "unknown error"}"
            }
        } finally {
            try {
                writer?.close()
            } catch (e: Exception) {
                Log.w(TAG, "Error finalizing writer: ${e.message}")
            }
            if (activeRecorder === recorder) {
                activeRecorder = null
            }
            safeReleaseRecorder(recorder)
            unregisterSilenceCallback()
            isCapturing = false
        }

        val durationMs = if (sampleRate > 0) (totalSamples * 1000L) / sampleRate else 0L
        val file = File(outputPath)
        val completedResult: CaptureResult? = if (file.exists() && file.length() > 0L && totalSamples > 0L) {
            CaptureResult(
                filePath = outputPath,
                durationMs = durationMs,
                audioSourceName = sourceName,
                wasSilenced = currentWasSilenced,
                peakRms = peakRms,
            ).also {
                Log.i(
                    TAG,
                    "Finished recording: $outputPath (${durationMs}ms, source=$sourceName, " +
                        "silenced=$currentWasSilenced, peakRms=$peakRms)"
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

    private fun registerSilenceCallback() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return
        val callback = object : AudioManager.AudioRecordingCallback() {
            override fun onRecordingConfigChanged(configs: List<AudioRecordingConfiguration>) {
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return
                val match = configs.firstOrNull { it.clientAudioSessionId == activeSessionId }
                    ?: return
                val silenced = match.isClientSilenced
                if (silenced != currentWasSilenced) {
                    currentWasSilenced = silenced
                    Log.w(TAG, "Mid-call silence state changed: isClientSilenced=$silenced")
                    listener.onSilenceStateChanged(silenced)
                }
            }
        }
        recordingCallback = callback
        try {
            audioManager.registerAudioRecordingCallback(callback, null)
        } catch (e: Exception) {
            Log.w(TAG, "Failed to register AudioRecordingCallback: ${e.message}")
        }
    }

    private fun unregisterSilenceCallback() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return
        recordingCallback?.let {
            try {
                audioManager.unregisterAudioRecordingCallback(it)
            } catch (_: Exception) {
            }
        }
        recordingCallback = null
    }

    private fun isSessionSilenced(sessionId: Int): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return false
        return try {
            val match = audioManager.activeRecordingConfigurations
                .firstOrNull { it.clientAudioSessionId == sessionId }
            match?.isClientSilenced ?: false
        } catch (_: Exception) {
            false
        }
    }

    private fun pickSampleRate(): Int {
        val preferred = AudioRecord.getMinBufferSize(
            PREFERRED_SAMPLE_RATE,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        )
        return if (preferred > 0) PREFERRED_SAMPLE_RATE else FALLBACK_SAMPLE_RATE
    }

    private fun resolveCandidateSources(sourceMode: String, accessibilityActive: Boolean): List<Int> {
        val defaultOrder = when {
            Build.VERSION.SDK_INT < Build.VERSION_CODES.P -> listOf(
                MediaRecorder.AudioSource.VOICE_CALL,
                MediaRecorder.AudioSource.VOICE_RECOGNITION,
                MediaRecorder.AudioSource.VOICE_COMMUNICATION,
                MediaRecorder.AudioSource.CAMCORDER,
                MediaRecorder.AudioSource.MIC,
            )
            accessibilityActive -> listOf(
                MediaRecorder.AudioSource.VOICE_RECOGNITION,
                MediaRecorder.AudioSource.VOICE_COMMUNICATION,
                MediaRecorder.AudioSource.VOICE_CALL,
                MediaRecorder.AudioSource.CAMCORDER,
                MediaRecorder.AudioSource.MIC,
            )
            else -> listOf(
                MediaRecorder.AudioSource.VOICE_COMMUNICATION,
                MediaRecorder.AudioSource.CAMCORDER,
                MediaRecorder.AudioSource.VOICE_RECOGNITION,
                MediaRecorder.AudioSource.MIC,
            )
        }

        val explicit = when (sourceMode) {
            "voice_recognition" -> MediaRecorder.AudioSource.VOICE_RECOGNITION
            "voice_communication" -> MediaRecorder.AudioSource.VOICE_COMMUNICATION
            "voice_call" -> MediaRecorder.AudioSource.VOICE_CALL
            "camcorder" -> MediaRecorder.AudioSource.CAMCORDER
            "mic" -> MediaRecorder.AudioSource.MIC
            else -> null
        } ?: return defaultOrder

        return buildList {
            add(explicit)
            addAll(defaultOrder.filter { it != explicit })
        }
    }

    private fun audioSourceToName(source: Int): String = when (source) {
        MediaRecorder.AudioSource.VOICE_CALL -> "VOICE_CALL"
        MediaRecorder.AudioSource.VOICE_RECOGNITION -> "VOICE_RECOGNITION"
        MediaRecorder.AudioSource.VOICE_COMMUNICATION -> "VOICE_COMMUNICATION"
        MediaRecorder.AudioSource.CAMCORDER -> "CAMCORDER"
        MediaRecorder.AudioSource.MIC -> "MIC"
        else -> "SOURCE_$source"
    }

    private fun safeReleaseRecorder(recorder: AudioRecord) {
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
}
