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
    private val helloFactory: () -> BridgeMessage.Hello
) {
    private var currentToken: String? = null
    private var currentRemoteWssUrl: String? = null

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
            pingIntervalMillis = 20_000L
        }
        install(HttpTimeout) {
            connectTimeoutMillis = 4_000L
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
        sessionJob?.cancel()
        sessionJob = scope.launch(Dispatchers.Default) {
            var backoffMs = 3_000L
            var hasWifiEverConnected = false

            while (isActive) {
                var lastError: String? = null
                var stayedConnected = false

                // 1) Prefer fast direct LAN WebSocket when a local IP is provided.
                if (cleanHost.isNotEmpty() && !directIsWss) {
                    val wsUrl = "ws://$cleanHost:$port/bridge"
                    emitConnectingIfNeeded(cleanHost, port, isRemote = false)
                    val (connected, err) = runWebSocketSession(
                        urlString = wsUrl,
                        displayHost = cleanHost,
                        displayPort = port,
                        isRemote = false
                    )
                    if (connected) {
                        hasWifiEverConnected = true
                        stayedConnected = true
                        backoffMs = 3_000L
                        // Give Wi-Fi one calm retry before falling back to Cloudflare.
                        if (isActive) {
                            delay(2_000L)
                            val (reconnected, retryErr) = runWebSocketSession(
                                urlString = wsUrl,
                                displayHost = cleanHost,
                                displayPort = port,
                                isRemote = false
                            )
                            if (reconnected) {
                                continue
                            }
                            lastError = retryErr
                        }
                    } else {
                        lastError = err
                        // If Wi-Fi worked before, retry it once more before falling back to tunnel.
                        if (hasWifiEverConnected && isActive) {
                            delay(2_000L)
                            val (reconnected, retryErr) = runWebSocketSession(
                                urlString = wsUrl,
                                displayHost = cleanHost,
                                displayPort = port,
                                isRemote = false
                            )
                            if (reconnected) {
                                backoffMs = 3_000L
                                continue
                            }
                            lastError = retryErr
                        }
                    }
                }

                // 2) Fallback to encrypted Cloudflare Tunnel WSS (stands by silently while Wi-Fi is active).
                if (isActive && !remoteUrl.isNullOrBlank()) {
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
                        backoffMs = 3_000L
                    } else {
                        lastError = err
                    }
                }

                if (!isActive) break
                if (!stayedConnected && lastError != null) {
                    _connectionState.value = ConnectionState.Error(lastError)
                }
                delay(if (stayedConnected) 4_000L else backoffMs)
                backoffMs = if (stayedConnected) 3_000L else (backoffMs * 2).coerceAtMost(20_000L)
            }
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
