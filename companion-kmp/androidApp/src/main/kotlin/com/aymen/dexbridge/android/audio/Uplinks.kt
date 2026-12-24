package com.aymen.dexbridge.android.audio

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioPlaybackCaptureConfiguration
import android.media.AudioRecord
import android.media.MediaRecorder
import android.media.audiofx.AcousticEchoCanceler
import android.media.projection.MediaProjection
import android.os.Build
import android.util.Log
import androidx.core.content.ContextCompat

enum class UpSource(val wire: String) {
    OFF("off"),
    MIC("mic"),
    PLAYBACK("playback");

    companion object {
        fun fromWire(value: String?): UpSource =
            entries.firstOrNull { it.wire == value } ?: OFF
    }
}

data class AudioStreamMode(
    val down: Boolean = true,
    val up: UpSource = UpSource.OFF
)

object AudioCapturePermissions {
    @Volatile var micServiceType: Boolean = false
    @Volatile var projection: MediaProjection? = null

    fun hasMicPermission(context: Context): Boolean =
        ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED

    val playbackSupported: Boolean get() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q
}

interface UplinkSource {
    val sampleRate: Int
    val channels: Int
    fun start()
    fun read(dest: ByteArray, offset: Int, length: Int): Int
    fun stop()
}

sealed interface UplinkResult {
    data class Opened(val source: UplinkSource) : UplinkResult
    data class Unavailable(val reason: String) : UplinkResult
}

class AndroidUplinkProvider(private val context: Context) {
    fun preflight(source: UpSource): String? = when (source) {
        UpSource.OFF -> null
        UpSource.MIC -> when {
            !AudioCapturePermissions.hasMicPermission(context) ->
                "Allow Microphone permission in GalaxDeck on the phone first."
            else -> null
        }
        UpSource.PLAYBACK -> when {
            !AudioCapturePermissions.playbackSupported ->
                "Capturing phone audio requires Android 10 or later."
            !AudioCapturePermissions.hasMicPermission(context) ->
                "Allow Microphone permission in GalaxDeck on the phone first."
            AudioCapturePermissions.projection == null ->
                "Open GalaxDeck on the phone and tap 'Allow Audio Capture'."
            else -> null
        }
    }

    fun open(source: UpSource, alsoPlaying: Boolean): UplinkResult {
        preflight(source)?.let { return UplinkResult.Unavailable(it) }
        return try {
            when (source) {
                UpSource.MIC -> UplinkResult.Opened(MicUplink(echoCancel = alsoPlaying))
                UpSource.PLAYBACK -> {
                    val proj = AudioCapturePermissions.projection
                        ?: return UplinkResult.Unavailable("Allow phone audio capture first.")
                    UplinkResult.Opened(PlaybackUplink(proj))
                }
                UpSource.OFF -> UplinkResult.Unavailable("No uplink source selected.")
            }
        } catch (t: Throwable) {
            Log.w("GalaxDeckUplink", "Failed to open $source", t)
            UplinkResult.Unavailable(t.message ?: "Phone refused to start audio capture.")
        }
    }
}

private const val UPLINK_RATE = 48000

private fun uplinkBufferBytes(channelMask: Int, channels: Int): Int = maxOf(
    AudioRecord.getMinBufferSize(UPLINK_RATE, channelMask, AudioFormat.ENCODING_PCM_16BIT),
    UPLINK_RATE / 25 * channels * 2
)

@SuppressLint("MissingPermission")
private class MicUplink(echoCancel: Boolean) : UplinkSource {
    override val sampleRate = UPLINK_RATE
    override val channels = 1

    private val record = AudioRecord(
        if (echoCancel) MediaRecorder.AudioSource.VOICE_COMMUNICATION else MediaRecorder.AudioSource.MIC,
        UPLINK_RATE,
        AudioFormat.CHANNEL_IN_MONO,
        AudioFormat.ENCODING_PCM_16BIT,
        uplinkBufferBytes(AudioFormat.CHANNEL_IN_MONO, 1)
    ).also {
        check(it.state == AudioRecord.STATE_INITIALIZED) { "Microphone is in use by another app." }
    }

    private val canceller: AcousticEchoCanceler? =
        if (echoCancel && AcousticEchoCanceler.isAvailable()) {
            AcousticEchoCanceler.create(record.audioSessionId)?.apply { enabled = true }
        } else null

    override fun start() = record.startRecording()
    override fun read(dest: ByteArray, offset: Int, length: Int): Int = record.read(dest, offset, length)
    override fun stop() {
        runCatching { record.stop() }
        canceller?.release()
        record.release()
    }
}

@SuppressLint("MissingPermission", "NewApi")
private class PlaybackUplink(projection: MediaProjection) : UplinkSource {
    override val sampleRate = UPLINK_RATE
    override val channels = 2

    private val record: AudioRecord = AudioRecord.Builder()
        .setAudioFormat(
            AudioFormat.Builder()
                .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                .setSampleRate(UPLINK_RATE)
                .setChannelMask(AudioFormat.CHANNEL_IN_STEREO)
                .build()
        )
        .setBufferSizeInBytes(uplinkBufferBytes(AudioFormat.CHANNEL_IN_STEREO, 2))
        .setAudioPlaybackCaptureConfig(
            AudioPlaybackCaptureConfiguration.Builder(projection)
                .addMatchingUsage(AudioAttributes.USAGE_MEDIA)
                .addMatchingUsage(AudioAttributes.USAGE_GAME)
                .addMatchingUsage(AudioAttributes.USAGE_UNKNOWN)
                .build()
        )
        .build()
        .also {
            check(it.state == AudioRecord.STATE_INITIALIZED) { "Phone refused to capture playback audio." }
        }

    override fun start() = record.startRecording()
    override fun read(dest: ByteArray, offset: Int, length: Int): Int = record.read(dest, offset, length)
    override fun stop() {
        runCatching { record.stop() }
        record.release()
    }
}
