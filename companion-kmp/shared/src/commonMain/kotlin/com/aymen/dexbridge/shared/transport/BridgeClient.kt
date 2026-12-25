package com.aymen.dexbridge.shared.transport

import com.aymen.dexbridge.shared.domain.ConnectionState
import com.aymen.dexbridge.shared.protocol.BridgeCodec
import com.aymen.dexbridge.shared.protocol.BridgeMessage
import io.ktor.client.HttpClient
import io.ktor.client.plugins.HttpTimeout
import io.ktor.client.plugins.websocket.WebSockets
import io.ktor.client.plugins.websocket.webSocket
import io.ktor.websocket.Frame
import io.ktor.websocket.readText
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

class BridgeClient(
    private val scope: CoroutineScope,
    private val isOnLocalNetwork: () -> Boolean = { true },
    private val helloFactory: () -> BridgeMessage.Hello
) {
    private var currentToken: String? = null
    private var currentRemoteWssUrl: String? = null
    private var lastHost: String = ""
    private var lastPort: Int = BridgeMessage.DEFAULT_PORT

    fun setPairingToken(token: String?) {
        currentToken = token
    }

    fun setRemoteWssUrl(wssUrl: String?) {
        currentRemoteWssUrl = wssUrl?.trim()?.takeIf {
            it.startsWith("wss://") || it.startsWith("https://")
        }?.replaceFirst("https://", "wss://")
            ?.removeSuffix("/")
    }

    private val httpClient = HttpClient {
        install(WebSockets) {
            pingIntervalMillis = 8_000L
        }
        install(HttpTimeout) {
            connectTimeoutMillis = 2_500L
        }
    }

    private val _connectionState = MutableStateFlow<ConnectionState>(ConnectionState.Disconnected)
    val connectionState: StateFlow<ConnectionState> = _connectionState.asStateFlow()

    private val _incomingMessages = MutableSharedFlow<BridgeMessage>(extraBufferCapacity = 64)
    val incomingMessages: SharedFlow<BridgeMessage> = _incomingMessages.asSharedFlow()

    private val outgoingQueue = Channel<BridgeMessage>(capacity = Channel.BUFFERED)
    private var sessionJob: Job? = null
    private var activeTargetKey: String? = null

    fun connect(
        host: String,
        port: Int = BridgeMessage.DEFAULT_PORT,
        remoteWssUrl: String? = currentRemoteWssUrl
    ) {
        if (remoteWssUrl != null) {
            setRemoteWssUrl(remoteWssUrl)
        }
        val cleanHost = host.trim()
        val directIsWss = cleanHost.startsWith("wss://") || cleanHost.startsWith("https://")
        val normalizedDirectWss = if (directIsWss) {
            cleanHost.replaceFirst("https://", "wss://").removeSuffix("/")
        } else null
        val remoteUrl = normalizedDirectWss ?: currentRemoteWssUrl
        val targetKey = "$cleanHost|$port|${remoteUrl.orEmpty()}"

        // Strict priority guard: never tear down an already-live Wi-Fi link or duplicate connect attempt.
        val currentState = _connectionState.value
        if (sessionJob?.isActive == true) {
            if (currentState is ConnectionState.Connected && !currentState.isRemote &&
                !directIsWss && currentState.host == cleanHost && currentState.port == port
            ) {
                return
            }
            if (targetKey == activeTargetKey &&
                (currentState is ConnectionState.Connected || currentState is ConnectionState.Connecting)
            ) {
                return
            }
        }

        activeTargetKey = targetKey
        lastHost = cleanHost
        lastPort = port
        sessionJob?.cancel()
        sessionJob = scope.launch(Dispatchers.Default) {
            var backoffMs = 2_500L

            while (isActive) {
                var lastError: String? = null
                var stayedConnected = false
                val onLocal = isOnLocalNetwork()

                // 1) Try direct LAN WebSocket only when on Wi-Fi/Ethernet (never waste time on 5G!).
                if (cleanHost.isNotEmpty() && !directIsWss && onLocal) {
                    val wsUrl = "ws://$cleanHost:$port/bridge"
                    emitConnectingIfNeeded(cleanHost, port, isRemote = false)
                    val (connected, err) = runWebSocketSession(
                        urlString = wsUrl,
                        displayHost = cleanHost,
                        displayPort = port,
                        isRemote = false
                    )
                    if (connected) {
                        stayedConnected = true
                        backoffMs = 2_500L
                    } else {
                        lastError = err
                    }
                }

                // 2) Immediately fall back to encrypted Cloudflare Tunnel WSS when LAN is down or on 5G.
                if (isActive && !remoteUrl.isNullOrBlank() && (!onLocal || !stayedConnected || cleanHost.isEmpty())) {
                    val wsUrl = if (remoteUrl.endsWith("/bridge")) remoteUrl else "$remoteUrl/bridge"
                    val displayHost = remoteUrl
                        .removePrefix("wss://")
                        .substringBefore("/")
                    emitConnectingIfNeeded(displayHost, 443, isRemote = true)
                    val (connected, err) = runWebSocketSession(
                        urlString = wsUrl,
                        displayHost = displayHost,
                        displayPort = 443,
                        isRemote = true
                    )
                    if (connected) {
                        stayedConnected = true
                        backoffMs = 2_500L
                    } else {
                        lastError = err
                    }
                }

                if (!isActive) break
                if (!stayedConnected && lastError != null) {
                    _connectionState.value = ConnectionState.Error(lastError)
                }
                delay(if (stayedConnected) 2_000L else backoffMs)
                backoffMs = if (stayedConnected) 2_500L else (backoffMs * 2).coerceAtMost(16_000L)
            }
        }
    }

    /**
     * Called by Android ConnectivityManager when the phone switches between Wi-Fi/hotspot and 5G/cellular.
     * Drops stale half-open sockets immediately and re-runs selection on the active transport.
     */
    fun onNetworkChanged(isLocalWifi: Boolean) {
        if (sessionJob == null) return
        val current = _connectionState.value
        val host = lastHost
        val remote = currentRemoteWssUrl
        if (host.isEmpty() && remote.isNullOrBlank()) return

        // If we dropped off Wi-Fi/hotspot onto 5G while still holding a stale Wi-Fi socket, switch right away.
        if (!isLocalWifi && current is ConnectionState.Connected && !current.isRemote && !remote.isNullOrBlank()) {
            activeTargetKey = null
            connect(host, lastPort, remote)
            return
        }
        // If we just joined Wi-Fi/hotspot while on Cloudflare, allow a clean re-check for direct LAN.
        if (isLocalWifi && current is ConnectionState.Connected && current.isRemote && host.isNotEmpty()) {
            activeTargetKey = null
            connect(host, lastPort, remote)
            return
        }
        // If currently stuck retrying/error, wake immediately on the new network.
        if (current is ConnectionState.Error || current is ConnectionState.Connecting) {
            activeTargetKey = null
            connect(host, lastPort, remote)
        }
    }

    private fun emitConnectingIfNeeded(host: String, port: Int, isRemote: Boolean) {
        val current = _connectionState.value
        if (current is ConnectionState.Connecting && current.isRemote == isRemote && current.host == host) {
            return
        }
        _connectionState.value = ConnectionState.Connecting(host, port, isRemote = isRemote)
    }

    private suspend fun runWebSocketSession(
        urlString: String,
        displayHost: String,
        displayPort: Int,
        isRemote: Boolean
    ): Pair<Boolean, String?> {
        var didConnect = false
        return try {
            httpClient.webSocket(urlString = urlString) {
                didConnect = true
                _connectionState.value = ConnectionState.Connected(displayHost, displayPort, isRemote = isRemote)

                val hello = helloFactory().copy(
                    pairingToken = currentToken,
                    transport = if (isRemote) "tunnel" else "wifi"
                )
                send(Frame.Text(BridgeCodec.encode(hello)))

                val senderJob = launch {
                    for (msg in outgoingQueue) {
                        send(Frame.Text(BridgeCodec.encode(msg)))
                    }
                }

                try {
                    for (frame in incoming) {
                        if (frame is Frame.Text) {
                            BridgeCodec.decode(frame.readText())?.let { decoded ->
                                _incomingMessages.emit(decoded)
                            }
                        }
                    }
                } finally {
                    senderJob.cancel()
                }
            }
            didConnect to null
        } catch (ce: CancellationException) {
            throw ce
        } catch (t: Throwable) {
            didConnect to (t.message ?: if (isRemote) "Tunnel unreachable" else "Wi-Fi unreachable")
        }
    }

    fun send(message: BridgeMessage): Boolean =
        outgoingQueue.trySend(message).isSuccess

    fun disconnect() {
        activeTargetKey = null
        sessionJob?.cancel()
        sessionJob = null
        _connectionState.value = ConnectionState.Disconnected
    }

    fun close() {
        disconnect()
        httpClient.close()
    }
}
