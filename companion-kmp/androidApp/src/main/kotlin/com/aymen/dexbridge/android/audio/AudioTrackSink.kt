package com.aymen.dexbridge.android.audio

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.os.Build
import android.os.Process
import android.util.Log
import kotlin.math.roundToInt

private const val TAG = "DexBridgeAudioSink"

class AudioTrackSink(
    private val sampleRate: Int,
    private val channels: Int,
    targetMs: Int,
    private val preferLowLatency: Boolean = true
) {
    private val channelMask = if (channels == 1) {
        AudioFormat.CHANNEL_OUT_MONO
    } else {
        AudioFormat.CHANNEL_OUT_STEREO
    }

    private val format = AudioFormat.Builder()
        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
        .setSampleRate(sampleRate)
        .setChannelMask(channelMask)
        .build()

    private val minBuffer = AudioTrack.getMinBufferSize(sampleRate, channelMask, AudioFormat.ENCODING_PCM_16BIT)
        .coerceAtLeast(1024)

    private val deviceBuffer = maxOf(minBuffer, bytesForMs(targetMs / 2))
    private var track: AudioTrack? = null
    private var speedFailed = false

    private val maxPlaybackRate =
        2 * AudioTrack.getNativeOutputSampleRate(AudioManager.STREAM_MUSIC).coerceAtLeast(sampleRate)

    val bytesPerWrite: Int = bytesForMs(10).coerceAtMost(deviceBuffer)

    private fun bytesForMs(ms: Int): Int = (sampleRate * ms / 1000) * channels * 2

    fun start() {
        var created = build(lowLatency = preferLowLatency)
        var rateControl = probeRateControl(created)

        if (!rateControl && preferLowLatency) {
            runCatching { created.release() }
            created = build(lowLatency = false)
            rateControl = probeRateControl(created)
        }

        speedFailed = !rateControl
        created.play()
        track = created
        Log.i(TAG, "AudioTrack started: ${sampleRate}Hz ${channels}ch rateControl=$rateControl")
    }

    private fun build(lowLatency: Boolean): AudioTrack {
        val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_MEDIA)
            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
            .apply {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    setAllowedCapturePolicy(AudioAttributes.ALLOW_CAPTURE_BY_NONE)
                }
            }
            .build()

        val builder = AudioTrack.Builder()
            .setAudioAttributes(attributes)
            .setAudioFormat(format)
            .setBufferSizeInBytes(deviceBuffer)
            .setTransferMode(AudioTrack.MODE_STREAM)

        if (lowLatency && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            builder.setPerformanceMode(AudioTrack.PERFORMANCE_MODE_LOW_LATENCY)
        }

        val created = builder.build()
        if (created.state != AudioTrack.STATE_INITIALIZED) {
            created.release()
            error("AudioTrack failed to initialize at $sampleRate Hz / ${channels}ch")
        }
        return created
    }

    private fun probeRateControl(candidate: AudioTrack): Boolean = try {
        val ok = candidate.setPlaybackRate(sampleRate + 1) == AudioTrack.SUCCESS
        if (ok) candidate.setPlaybackRate(sampleRate)
        ok
    } catch (_: IllegalStateException) {
        false
    }

    fun onPlaybackThread() {
        runCatching { Process.setThreadPriority(Process.THREAD_PRIORITY_URGENT_AUDIO) }
    }

    fun setVolume(volume: Float) {
        runCatching { track?.setVolume(volume.coerceIn(0f, 1f)) }
    }

    fun write(data: ByteArray, offset: Int, length: Int): Int =
        track?.write(data, offset, length, AudioTrack.WRITE_BLOCKING) ?: -1

    fun setSpeed(speed: Double): Boolean {
        if (speedFailed) return false
        val t = track ?: return false
        val targetRate = (sampleRate * speed).roundToInt().coerceIn(sampleRate / 2, maxPlaybackRate)
        return try {
            val res = t.setPlaybackRate(targetRate)
            if (res != AudioTrack.SUCCESS) {
                speedFailed = true
                false
            } else {
                true
            }
        } catch (_: IllegalStateException) {
            speedFailed = true
            false
        }
    }

    fun stop() {
        val t = track ?: return
        track = null
        runCatching {
            t.pause()
            t.flush()
            t.stop()
            t.release()
        }
    }
}
