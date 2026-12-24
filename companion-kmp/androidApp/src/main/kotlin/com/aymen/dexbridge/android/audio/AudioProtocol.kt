package com.aymen.dexbridge.android.audio

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

object AudioProto {
    const val VERSION = 1
    const val PORT = 47896
    const val HEADER_SIZE = 8
    const val MAX_PAYLOAD = 65535

    const val AUDIO: Byte = 0
    const val PING: Byte = 1
    const val PONG: Byte = 2
    const val STATS: Byte = 3
    const val BYE: Byte = 4
    const val CONTROL: Byte = 5
    const val CAP_DUPLEX = "duplex"

    val json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
    }

    fun encodeHeader(type: Byte, flags: Byte = 0, length: Int, seq: Long): ByteArray {
        val out = ByteArray(HEADER_SIZE)
        out[0] = type
        out[1] = flags
        out[2] = ((length ushr 8) and 0xFF).toByte()
        out[3] = (length and 0xFF).toByte()
        out[4] = ((seq ushr 24) and 0xFF).toByte()
        out[5] = ((seq ushr 16) and 0xFF).toByte()
        out[6] = ((seq ushr 8) and 0xFF).toByte()
        out[7] = (seq and 0xFF).toByte()
        return out
    }

    data class FrameHeader(val type: Byte, val flags: Byte, val length: Int, val seq: Long)

    fun decodeHeader(buf: ByteArray): FrameHeader {
        val len = ((buf[2].toInt() and 0xFF) shl 8) or (buf[3].toInt() and 0xFF)
        val seq = ((buf[4].toLong() and 0xFF) shl 24) or
            ((buf[5].toLong() and 0xFF) shl 16) or
            ((buf[6].toLong() and 0xFF) shl 8) or
            (buf[7].toLong() and 0xFF)
        return FrameHeader(buf[0], buf[1], len, seq)
    }
}

@Serializable
data class AudioHello(
    val v: Int = AudioProto.VERSION,
    val role: String = "sink",
    val token: String,
    val name: String,
    val caps: List<String>? = null
)

@Serializable
data class AudioWelcome(
    val v: Int = AudioProto.VERSION,
    val ok: Boolean,
    val rate: Int = 48000,
    val ch: Int = 2,
    val fmt: String = "pcm_s16le",
    val block: Int = 480,
    val name: String = "",
    val err: String? = null,
    val src: String? = null
)

@Serializable
data class AudioClientStats(
    val bufMs: Int,
    val under: Int,
    val lost: Int,
    val speed: Double
)

@Serializable
data class AudioControlMessage(
    val t: String,
    val down: Boolean? = null,
    val up: String? = null,
    val upRate: Int? = null,
    val upCh: Int? = null,
    val reason: String? = null
) {
    companion object {
        const val KIND_MODE = "mode"
        const val KIND_SET_MODE = "set_mode"
        const val KIND_REFUSED = "refused"
    }
}
