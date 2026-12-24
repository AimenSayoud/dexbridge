package com.aymen.dexbridge.shared.protocol

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

@Serializable
sealed interface BridgeMessage {

    @Serializable
    @SerialName("hello")
    data class Hello(
        val deviceName: String,
        val model: String,
        val androidSdk: Int,
        val pairingToken: String? = null,
        val transport: String? = null,
        val protocolVersion: Int = PROTOCOL_VERSION
    ) : BridgeMessage

    @Serializable
    @SerialName("telemetry")
    data class Telemetry(
        val batteryPercent: Int,
        val isCharging: Boolean,
        val temperatureCelsius: Double,
        val thermalStatus: String
    ) : BridgeMessage

    @Serializable
    @SerialName("notification")
    data class NotificationEvent(
        val key: String,
        val packageName: String,
        val appName: String,
        val title: String,
        val text: String,
        val canReply: Boolean,
        val otpCode: String? = null,
        val timestampMs: Long
    ) : BridgeMessage

    @Serializable
    @SerialName("notification_action")
    data class NotificationAction(
        val key: String,
        val action: ActionType,
        val replyText: String? = null
    ) : BridgeMessage {
        @Serializable
        enum class ActionType {
            DISMISS,
            REPLY
        }
    }

    @Serializable
    @SerialName("share_payload")
    data class SharePayload(
        val kind: Kind,
        val content: String,
        val title: String? = null
    ) : BridgeMessage {
        @Serializable
        enum class Kind {
            URL,
            TEXT,
            CLIPBOARD
        }
    }

    @Serializable
    @SerialName("mac_command")
    data class MacCommand(
        val command: CommandType,
        val argument: String? = null
    ) : BridgeMessage {
        @Serializable
        enum class CommandType {
            SNAP_DEX,
            TOGGLE_PRIVACY_SHIELD,
            SET_AUDIO_MAC,
            SET_AUDIO_PHONE,
            SET_AUDIO_BOTH,
            TOGGLE_PHONE_MIC,
            TOGGLE_VOICE_MEMO,
            MEDIA_PLAY_PAUSE,
            FOCUS_DEX,
            WINDOW_SNAP_LEFT,
            WINDOW_SNAP_RIGHT,
            WINDOW_MAXIMIZE,
            WINDOW_CENTER,
            SPACE_LEFT,
            SPACE_RIGHT,
            MISSION_CONTROL,
            RUN_MACRO_SCRIPT,
            LAUNCH_MAC_APP,
            OPEN_MAC_URL,
            LOCK_MAC,
            ANDROID_SNAP_LEFT,
            ANDROID_SNAP_RIGHT,
            ANDROID_SNAP_FULL,
            ANDROID_FORCE_RESIZABLE,
            ANDROID_PULL_PHONE_APP
        }
    }

    @Serializable
    @SerialName("mac_telemetry")
    data class MacTelemetry(
        val cpuPercent: Int,
        val ramPercent: Int,
        val ramUsedGb: Double,
        val ramTotalGb: Double,
        val batteryPercent: Int,
        val isCharging: Boolean,
        val activeDisplay: String
    ) : BridgeMessage

    @Serializable
    @SerialName("keyboard_input")
    data class KeyboardInput(
        val text: String? = null,
        val key: SpecialKey? = null
    ) : BridgeMessage {
        @Serializable
        enum class SpecialKey {
            ENTER,
            BACKSPACE,
            TAB,
            ESCAPE,
            UP,
            DOWN,
            LEFT,
            RIGHT,
            CMD_C,
            CMD_V,
            CMD_Z,
            SPOTLIGHT
        }
    }

    @Serializable
    @SerialName("now_playing")
    data class NowPlaying(
        val title: String,
        val artist: String,
        val source: String,
        val isPlaying: Boolean
    ) : BridgeMessage

    @Serializable
    @SerialName("trackpad")
    data class TrackpadEvent(
        val action: TrackpadAction,
        val dx: Float = 0f,
        val dy: Float = 0f,
        val scrollY: Float = 0f,
        val scrollX: Float = 0f
    ) : BridgeMessage {
        @Serializable
        enum class TrackpadAction {
            MOVE,
            LEFT_DOWN,
            DRAG,
            LEFT_UP,
            LEFT_CLICK,
            RIGHT_CLICK,
            DOUBLE_CLICK,
            SCROLL
        }
    }

    @Serializable
    @SerialName("file_received")
    data class FileReceived(
        val name: String,
        val remotePath: String,
        val isDirectory: Boolean = false,
        val timestampMs: Long = 0L
    ) : BridgeMessage

    /** Mac -> phone: a file is ready to pull from the binary port (works without ADB). */
    @Serializable
    @SerialName("file_offer")
    data class FileOffer(
        val offerId: String,
        val name: String,
        val size: Long = -1L,
        val mimeType: String = "application/octet-stream"
    ) : BridgeMessage

    /** Mac -> phone: start/stop pulling Mac PCM audio from AudioBridgeServer (no ADB). */
    @Serializable
    @SerialName("mac_audio_stream")
    data class MacAudioStream(
        val enabled: Boolean,
        val port: Int = 47896
    ) : BridgeMessage

    @Serializable
    @SerialName("heartbeat")
    data class Heartbeat(
        val timestampMs: Long
    ) : BridgeMessage

    companion object {
        const val PROTOCOL_VERSION = 1
        const val DEFAULT_PORT = 47892
        const val MDNS_SERVICE_TYPE = "_galaxdeck._tcp."
    }
}
