package com.aymen.dexbridge.shared.protocol

import kotlinx.serialization.json.Json

object BridgeCodec {
    val json: Json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
        classDiscriminator = "type"
    }

    fun encode(message: BridgeMessage): String =
        json.encodeToString(BridgeMessage.serializer(), message)

    fun decode(raw: String): BridgeMessage? =
        runCatching {
            json.decodeFromString(BridgeMessage.serializer(), raw)
        }.getOrNull()
}
