package com.aymen.dexbridge.shared.domain

sealed interface ConnectionState {
    data object Disconnected : ConnectionState
    data object Discovering : ConnectionState
    data class Connecting(val host: String, val port: Int, val isRemote: Boolean = false) : ConnectionState
    data class Connected(val host: String, val port: Int, val isRemote: Boolean = false) : ConnectionState
    data class Error(val message: String) : ConnectionState
}

data class DiscoveredMacHost(
    val name: String,
    val host: String,
    val port: Int
)
