package com.example.recordd

import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.abs
import kotlin.math.sqrt
import kotlin.math.tanh

internal const val DEFAULT_AAC_BIT_RATE = 64_000

internal fun bytesToShorts(bytes: ByteArray, length: Int): ShortArray {
    val count = length / 2
    val shorts = ShortArray(count)
    ByteBuffer.wrap(bytes, 0, count * 2)
        .order(ByteOrder.LITTLE_ENDIAN)
        .asShortBuffer()
        .get(shorts)
    return shorts
}

internal fun shortsToBytes(shorts: ShortArray): ByteArray {
    val bytes = ByteArray(shorts.size * 2)
    ByteBuffer.wrap(bytes)
        .order(ByteOrder.LITTLE_ENDIAN)
        .asShortBuffer()
        .put(shorts)
    return bytes
}

/**
 * Real-time Auto-Gain Control with tanh soft limiter.
 * Shared by both on-device AudioRecord and built-in UID-2000 digital capture engine.
 */
internal class AutoGainProcessor(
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

internal interface AudioFileWriter {
    fun write(pcmBytes: ByteArray)
    fun close()
}

internal class AacM4aWriter(
    outputPath: String,
    private val sampleRate: Int,
    bitRate: Int = DEFAULT_AAC_BIT_RATE,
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
        try {
            codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            codec.start()
        } catch (e: Exception) {
            try {
                codec.release()
            } catch (_: Exception) {
            }
            throw e
        }

        muxer = try {
            MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        } catch (e: Exception) {
            try {
                codec.stop()
            } catch (_: Exception) {
            }
            try {
                codec.release()
            } catch (_: Exception) {
            }
            throw e
        }
    }

    override fun write(pcmBytes: ByteArray) {
        var offset = 0
        var stalledLoops = 0
        while (offset < pcmBytes.size) {
            val inputIndex = codec.dequeueInputBuffer(10_000)
            if (inputIndex >= 0) {
                stalledLoops = 0
                val inputBuffer = codec.getInputBuffer(inputIndex) ?: break
                inputBuffer.clear()
                val toCopy = minOf(inputBuffer.remaining(), pcmBytes.size - offset)
                inputBuffer.put(pcmBytes, offset, toCopy)
                val ptsUs = (totalInputBytes / 2L) * 1_000_000L / sampleRate
                codec.queueInputBuffer(inputIndex, 0, toCopy, ptsUs, 0)
                totalInputBytes += toCopy
                offset += toCopy
            } else {
                stalledLoops++
                if (stalledLoops > 200) {
                    throw IllegalStateException("AAC encoder input stalled")
                }
            }
            drainEncoder(endOfStream = false)
        }
    }

    override fun close() {
        try {
            var eosQueued = false
            for (attempt in 0 until 20) {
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
                    eosQueued = true
                    break
                }
                drainEncoder(endOfStream = false)
            }
            if (eosQueued) {
                drainEncoder(endOfStream = true)
            } else {
                drainEncoder(endOfStream = false)
            }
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

internal class WavFileWriter(
    outputPath: String,
    private val sampleRate: Int,
) : AudioFileWriter {
    private val raf = RandomAccessFile(outputPath, "rw")
    private var dataBytesWritten = 0L

    init {
        try {
            raf.setLength(0)
            raf.write(ByteArray(44)) // Header placeholder.
        } catch (e: Exception) {
            try {
                raf.close()
            } catch (_: Exception) {
            }
            throw e
        }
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
