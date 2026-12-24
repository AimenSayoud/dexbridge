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

    fun connect(
        host: String,
        port: Int = BridgeMessage.DEFAULT_PORT,
        remoteWssUrl: String? = currentRemoteWssUrl
    ) {
        if (remoteWssUrl != null) {
            setRemoteWssUrl(remoteWssUrl)
        }
        sessionJob?.cancel()
        sessionJob = scope.launch(Dispatchers.Default) {
            var backoffMs = 1_500L
            while (isActive) {
                var lastError: String? = null
                val cleanHost = host.trim()
                val directIsWss = cleanHost.startsWith("wss://") || cleanHost.startsWith("https://")
                val normalizedDirectWss = if (directIsWss) {
                    cleanHost.replaceFirst("https://", "wss://").removeSuffix("/")
                } else null

                val remoteUrl = normalizedDirectWss ?: currentRemoteWssUrl

                // 1) Prefer fast direct LAN WebSocket when a local IP is provided.
                if (cleanHost.isNotEmpty() && !directIsWss) {
                    val wsUrl = "ws://$cleanHost:$port/bridge"
                    _connectionState.value = ConnectionState.Connecting(cleanHost, port, isRemote = false)
                    val result = runWebSocketSession(
                        urlString = wsUrl,
                        displayHost = cleanHost,
                        displayPort = port,
                        isRemote = false
                    )
                    if (result == null) {
                        backoffMs = 1_500L
                    } else {
                        lastError = result
                    }
                }

                // 2) Fallback to encrypted Cloudflare Tunnel WSS (works over 5G / dorm Wi-Fi).
                if (isActive && !remoteUrl.isNullOrBlank()) {
                    val wsUrl = if (remoteUrl.endsWith("/bridge")) remoteUrl else "$remoteUrl/bridge"
                    val displayHost = remoteUrl
                        .removePrefix("wss://")
                        .substringBefore("/")
                    _connectionState.value = ConnectionState.Connecting(displayHost, 443, isRemote = true)
                    val result = runWebSocketSession(
                        urlString = wsUrl,
                        displayHost = displayHost,
                        displayPort = 443,
                        isRemote = true
                    )
                    if (result == null) {
                        backoffMs = 1_500L
                    } else {
                        lastError = result
                    }
                }

                if (!isActive) break
                if (lastError != null) {
                    _connectionState.value = ConnectionState.Error(lastError)
                }
                delay(backoffMs)
                backoffMs = (backoffMs * 2).coerceAtMost(8_000L)
            }
        }
    }

    private suspend fun runWebSocketSession(
        urlString: String,
        displayHost: String,
        displayPort: Int,
        isRemote: Boolean
    ): String? {
        return try {
            httpClient.webSocket(urlString = urlString) {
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
            null
        } catch (ce: CancellationException) {
            throw ce
        } catch (t: Throwable) {
            t.message ?: if (isRemote) "Tunnel unreachable" else "Wi-Fi unreachable"
        }
    }

    fun send(message: BridgeMessage): Boolean =
        outgoingQueue.trySend(message).isSuccess

    fun disconnect() {
        sessionJob?.cancel()
        sessionJob = null
        _connectionState.value = ConnectionState.Disconnected
    }

    fun close() {
        disconnect()
        httpClient.close()
    }
}
