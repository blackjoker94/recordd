package com.example.recordd

import android.annotation.SuppressLint
import android.content.Context
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioRecordingConfiguration
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import android.media.MediaRecorder
import android.os.Build
import android.util.Log
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.abs
import kotlin.math.sqrt
import kotlin.math.tanh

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
        private const val AAC_BIT_RATE = 64_000
        private const val PROBE_DURATION_MS = 500
    }

    private val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val stopRequested = AtomicBoolean(false)
    private var captureThread: Thread? = null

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
        val sourceName = audioSourceToName(sourceId)
        currentSourceName = sourceName
        currentWasSilenced = initialSilenced
        activeSessionId = recorder.audioSessionId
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
        if (!isCapturing && captureThread == null) return lastResult
        stopRequested.set(true)
        try {
            captureThread?.join(4_000)
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
        }
        captureThread = null
        unregisterSilenceCallback()
        isCapturing = false
        return lastResult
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
        try {
            writer = try {
                AacM4aWriter(m4aPath, sampleRate, AAC_BIT_RATE)
            } catch (e: Exception) {
                Log.w(TAG, "AAC encoder unavailable (${e.message}); falling back to WAV")
                outputPath = wavPath
                WavFileWriter(wavPath, sampleRate)
            }

            // Write preserved probe buffer first so we don't drop the first 500ms of speech.
            if (probeBytes.isNotEmpty()) {
                val samples = bytesToShorts(probeBytes, probeBytes.size)
                val rms = dsp.process(samples)
                if (rms > peakRms) peakRms = rms
                writer.write(shortsToBytes(samples))
                totalSamples += samples.size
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
                    break
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "Capture loop failed: ${e.message}", e)
            listener.onError("Recording interrupted: ${e.message ?: "unknown error"}")
        } finally {
            try {
                writer?.close()
            } catch (e: Exception) {
                Log.w(TAG, "Error finalizing writer: ${e.message}")
            }
            safeReleaseRecorder(recorder)
            unregisterSilenceCallback()
            isCapturing = false
        }

        val durationMs = if (sampleRate > 0) (totalSamples * 1000L) / sampleRate else 0L
        val file = File(outputPath)
        if (file.exists() && file.length() > 0L) {
            lastResult = CaptureResult(
                filePath = outputPath,
                durationMs = durationMs,
                audioSourceName = sourceName,
                wasSilenced = currentWasSilenced,
                peakRms = peakRms,
            )
            Log.i(
                TAG,
                "Finished recording: $outputPath (${durationMs}ms, source=$sourceName, " +
                    "silenced=$currentWasSilenced, peakRms=$peakRms)"
            )
        } else {
            lastResult = null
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

    private fun bytesToShorts(bytes: ByteArray, length: Int): ShortArray {
        val count = length / 2
        val shorts = ShortArray(count)
        ByteBuffer.wrap(bytes, 0, count * 2)
            .order(ByteOrder.LITTLE_ENDIAN)
            .asShortBuffer()
            .get(shorts)
        return shorts
    }

    private fun shortsToBytes(shorts: ShortArray): ByteArray {
        val bytes = ByteArray(shorts.size * 2)
        ByteBuffer.wrap(bytes)
            .order(ByteOrder.LITTLE_ENDIAN)
            .asShortBuffer()
            .put(shorts)
        return bytes
    }

    // ── Real-time Auto-Gain + Soft Limiter ───────────────────────────────────

    private class AutoGainProcessor(
        private val enabled: Boolean,
        private val maxGain: Float,
    ) {
        private var currentGain = 1.0f

        fun process(samples: ShortArray): Float {
            if (samples.isEmpty()) return 0f

            var sumSq = 0.0
            for (s in samples) {
                val n = s / 32768.0
                sumSq += n * n
            }
            val rms = sqrt(sumSq / samples.size).toFloat()
            if (!enabled) return rms

            val targetRms = 0.22f
            val noiseGate = 0.002f
            val desiredGain = if (rms < noiseGate) {
                1.0f
            } else {
                (targetRms / rms).coerceIn(1.0f, maxGain)
            }

            // Fast attack when volume spikes, slow release when quiet.
            val alpha = if (desiredGain < currentGain) 0.45f else 0.08f
            currentGain += (desiredGain - currentGain) * alpha

            for (i in samples.indices) {
                val boosted = (samples[i] / 32768.0f) * currentGain
                val limited = if (abs(boosted) > 0.85f) {
                    val sign = if (boosted >= 0f) 1f else -1f
                    sign * (0.85f + 0.15f * tanh(((abs(boosted) - 0.85f) / 0.15f).toDouble()).toFloat())
                } else {
                    boosted
                }
                samples[i] = (limited * 32767.0f).toInt().coerceIn(-32768, 32767).toShort()
            }
            return rms
        }
    }

    // ── Writers (AAC .m4a primary, PCM .wav fallback) ────────────────────────

    private interface AudioFileWriter {
        fun write(pcmBytes: ByteArray)
        fun close()
    }

    private class AacM4aWriter(
        outputPath: String,
        private val sampleRate: Int,
        bitRate: Int,
    ) : AudioFileWriter {
        private val codec: MediaCodec
        private val muxer: MediaMuxer
        private val bufferInfo = MediaCodec.BufferInfo()
        private var trackIndex = -1
        private var muxerStarted = false
        private var totalInputBytes = 0L

        init {
            val format = MediaFormat.createAudioFormat(
                MediaFormat.MIMETYPE_AUDIO_AAC,
                sampleRate,
                1
            ).apply {
                setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
                setInteger(MediaFormat.KEY_BIT_RATE, bitRate)
                setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 16_384)
            }

            codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC)
            codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            codec.start()

            muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        }

        override fun write(pcmBytes: ByteArray) {
            var offset = 0
            while (offset < pcmBytes.size) {
                val inputIndex = codec.dequeueInputBuffer(10_000)
                if (inputIndex >= 0) {
                    val inputBuffer = codec.getInputBuffer(inputIndex) ?: break
                    inputBuffer.clear()
                    val toCopy = minOf(inputBuffer.remaining(), pcmBytes.size - offset)
                    inputBuffer.put(pcmBytes, offset, toCopy)
                    val ptsUs = (totalInputBytes / 2L) * 1_000_000L / sampleRate
                    codec.queueInputBuffer(inputIndex, 0, toCopy, ptsUs, 0)
                    totalInputBytes += toCopy
                    offset += toCopy
                }
                drainEncoder(endOfStream = false)
            }
        }

        override fun close() {
            try {
                val inputIndex = codec.dequeueInputBuffer(10_000)
                if (inputIndex >= 0) {
                    val ptsUs = (totalInputBytes / 2L) * 1_000_000L / sampleRate
                    codec.queueInputBuffer(
                        inputIndex,
                        0,
                        0,
                        ptsUs,
                        MediaCodec.BUFFER_FLAG_END_OF_STREAM
                    )
                }
                drainEncoder(endOfStream = true)
            } finally {
                try {
                    codec.stop()
                } catch (_: Exception) {
                }
                try {
                    codec.release()
                } catch (_: Exception) {
                }
                try {
                    if (muxerStarted) {
                        muxer.stop()
                    }
                } catch (_: Exception) {
                }
                try {
                    muxer.release()
                } catch (_: Exception) {
                }
            }
        }

        private fun drainEncoder(endOfStream: Boolean) {
            var loops = 0
            while (loops < 100) {
                loops++
                val outputIndex = codec.dequeueOutputBuffer(bufferInfo, if (endOfStream) 10_000 else 0)
                when {
                    outputIndex == MediaCodec.INFO_TRY_AGAIN_LATER -> {
                        if (!endOfStream) return
                        if (loops > 25) return
                    }
                    outputIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                        if (!muxerStarted) {
                            trackIndex = muxer.addTrack(codec.outputFormat)
                            muxer.start()
                            muxerStarted = true
                        }
                    }
                    outputIndex >= 0 -> {
                        val outputBuffer = codec.getOutputBuffer(outputIndex)
                        if (outputBuffer != null &&
                            bufferInfo.size > 0 &&
                            (bufferInfo.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0 &&
                            muxerStarted
                        ) {
                            outputBuffer.position(bufferInfo.offset)
                            outputBuffer.limit(bufferInfo.offset + bufferInfo.size)
                            muxer.writeSampleData(trackIndex, outputBuffer, bufferInfo)
                        }
                        codec.releaseOutputBuffer(outputIndex, false)
                        if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                            return
                        }
                    }
                }
            }
        }
    }

    private class WavFileWriter(
        outputPath: String,
        private val sampleRate: Int,
    ) : AudioFileWriter {
        private val raf = RandomAccessFile(outputPath, "rw")
        private var dataBytesWritten = 0L

        init {
            raf.setLength(0)
            raf.write(ByteArray(44)) // Header placeholder.
        }

        override fun write(pcmBytes: ByteArray) {
            raf.write(pcmBytes)
            dataBytesWritten += pcmBytes.size
        }

        override fun close() {
            try {
                val byteRate = sampleRate * 2
                val header = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN).apply {
                    put("RIFF".toByteArray(Charsets.US_ASCII))
                    putInt((36 + dataBytesWritten).toInt())
                    put("WAVE".toByteArray(Charsets.US_ASCII))
                    put("fmt ".toByteArray(Charsets.US_ASCII))
                    putInt(16) // PCM chunk size
                    putShort(1) // PCM format
                    putShort(1) // Mono
                    putInt(sampleRate)
                    putInt(byteRate)
                    putShort(2) // Block align
                    putShort(16) // Bits per sample
                    put("data".toByteArray(Charsets.US_ASCII))
                    putInt(dataBytesWritten.toInt())
                }.array()
                raf.seek(0)
                raf.write(header)
            } finally {
                raf.close()
            }
        }
    }
}
