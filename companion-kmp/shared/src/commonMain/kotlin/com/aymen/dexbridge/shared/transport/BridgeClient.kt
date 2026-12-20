package com.aymen.dexbridge.shared.transport

import com.aymen.dexbridge.shared.domain.ConnectionState
import com.aymen.dexbridge.shared.protocol.BridgeCodec
import com.aymen.dexbridge.shared.protocol.BridgeMessage
import io.ktor.client.HttpClient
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

    fun setPairingToken(token: String?) {
        currentToken = token
    }
    private val httpClient = HttpClient {
        install(WebSockets)
    }

    private val _connectionState = MutableStateFlow<ConnectionState>(ConnectionState.Disconnected)
    val connectionState: StateFlow<ConnectionState> = _connectionState.asStateFlow()

    private val _incomingMessages = MutableSharedFlow<BridgeMessage>(extraBufferCapacity = 64)
    val incomingMessages: SharedFlow<BridgeMessage> = _incomingMessages.asSharedFlow()

    private val outgoingQueue = Channel<BridgeMessage>(capacity = Channel.BUFFERED)
    private var sessionJob: Job? = null

    fun connect(host: String, port: Int = BridgeMessage.DEFAULT_PORT) {
        sessionJob?.cancel()
        sessionJob = scope.launch(Dispatchers.Default) {
            var backoffMs = 1_500L
            while (isActive) {
                _connectionState.value = ConnectionState.Connecting(host, port)
                try {
                    httpClient.webSocket(host = host, port = port, path = "/bridge") {
                        _connectionState.value = ConnectionState.Connected(host, port)
                        backoffMs = 1_500L

                        val hello = helloFactory().copy(pairingToken = currentToken)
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
                } catch (ce: CancellationException) {
                    throw ce
                } catch (t: Throwable) {
                    _connectionState.value = ConnectionState.Error(t.message ?: "Connection failed")
                }

                if (!isActive) break
                delay(backoffMs)
                backoffMs = (backoffMs * 2).coerceAtMost(10_000L)
            }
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
