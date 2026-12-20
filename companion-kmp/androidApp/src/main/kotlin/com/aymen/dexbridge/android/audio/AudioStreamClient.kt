package com.aymen.dexbridge.android.audio

import android.os.Build
import android.util.Log
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import java.io.BufferedInputStream
import java.io.ByteArrayOutputStream
import java.io.DataInputStream
import java.io.OutputStream
import java.net.InetSocketAddress
import java.net.Socket
import java.util.concurrent.atomic.AtomicBoolean

private const val TAG = "DexBridgeAudioClient"

sealed interface AudioPlaybackState {
    data object Idle : AudioPlaybackState
    data class Connecting(val host: String) : AudioPlaybackState
    data class Playing(val host: String, val bufferMs: Int, val lost: Int) : AudioPlaybackState
    data class Error(val message: String) : AudioPlaybackState
}

/**
 * Connects to Mac's AudioBridgeServer (TCP :47896), receives 10 ms PCM frames,
 * buffers them in JitterBuffer, and plays via AudioTrackSink without ADB.
 */
class AudioStreamClient(private val scope: CoroutineScope) {
    private val _state = MutableStateFlow<AudioPlaybackState>(AudioPlaybackState.Idle)
    val state: StateFlow<AudioPlaybackState> = _state.asStateFlow()

    private var job: Job? = null
    private var activeSocket: Socket? = null
    private val writeLock = Any()

    fun start(host: String, token: String, port: Int = AudioProto.PORT) {
        stop()
        job = scope.launch(Dispatchers.IO) {
            var backoffMs = 1_500L
            while (isActive) {
                _state.value = AudioPlaybackState.Connecting(host)
                try {
                    runSession(host, port, token)
                    backoffMs = 1_500L
                } catch (t: Throwable) {
                    if (!isActive) break
                    Log.w(TAG, "Audio stream error: ${t.message}")
                    _state.value = AudioPlaybackState.Error(t.message ?: "Audio stream failed")
                }
                if (!isActive) break
                delay(backoffMs)
                backoffMs = (backoffMs * 2).coerceAtMost(8_000L)
            }
        }
    }

    fun stop() {
        job?.cancel()
        job = null
        runCatching { activeSocket?.close() }
        activeSocket = null
        _state.value = AudioPlaybackState.Idle
    }

    private fun runSession(host: String, port: Int, token: String) {
        Socket().use { socket ->
            activeSocket = socket
            socket.tcpNoDelay = true
            socket.soTimeout = 6_000
            socket.connect(InetSocketAddress(host, port), 4_000)

            val out = socket.getOutputStream()
            val input = DataInputStream(BufferedInputStream(socket.getInputStream(), 16_384))

            val hello = AudioProto.json.encodeToString(
                AudioHello.serializer(),
                AudioHello(token = token, name = "${Build.MANUFACTURER} ${Build.MODEL}")
            ) + "\n"
            synchronized(writeLock) {
                out.write(hello.toByteArray(Charsets.UTF_8))
                out.flush()
            }

            val welcomeLine = readLine(input) ?: error("Server closed before WELCOME")
            val welcome = AudioProto.json.decodeFromString(AudioWelcome.serializer(), welcomeLine)
            if (!welcome.ok) error(welcome.err ?: "Rejected by Mac")

            val jitter = JitterBuffer(welcome.rate, welcome.ch, targetMs = 90, maxMs = 240)
            val sink = AudioTrackSink(welcome.rate, welcome.ch, targetMs = 90)
            val running = AtomicBoolean(true)
            var expectedSeq: Long? = null
            var lost = 0
            var currentSpeed = 1.0

            val playbackThread = Thread({
                sink.onPlaybackThread()
                try {
                    // Pre-fill up to targetMs before starting playback.
                    while (running.get() && jitter.bufferedMs < jitter.targetMs) {
                        Thread.sleep(5)
                    }
                    if (!running.get()) return@Thread
                    jitter.trimTo(jitter.targetMs + 20, countAsOverrun = false)
                    sink.start()

                    val writeBuf = ByteArray(sink.bytesPerWrite)
                    var tick = 0
                    while (running.get()) {
                        jitter.pull(writeBuf, writeBuf.size)
                        val written = sink.write(writeBuf, 0, writeBuf.size)
                        if (written < 0) break

                        tick++
                        if (tick % 20 == 0) {
                            val targetSpeed = jitter.speedCorrection()
                            if (sink.setSpeed(targetSpeed)) {
                                currentSpeed = targetSpeed
                            } else if (jitter.bufferedMs > jitter.targetMs + 40) {
                                jitter.trimTo(jitter.targetMs)
                            }
                            _state.value = AudioPlaybackState.Playing(host, jitter.bufferedMs, lost)
                        }
                    }
                } catch (_: InterruptedException) {
                } finally {
                    sink.stop()
                }
            }, "DexBridgeAudioPlayback").apply { start() }

            val headerBuf = ByteArray(AudioProto.HEADER_SIZE)
            var lastStatsAt = System.currentTimeMillis()
            try {
                while (!socket.isClosed) {
                    input.readFully(headerBuf)
                    val hdr = AudioProto.decodeHeader(headerBuf)
                    if (hdr.length < 0 || hdr.length > AudioProto.MAX_PAYLOAD) {
                        error("Invalid frame length ${hdr.length}")
                    }
                    val payload = ByteArray(hdr.length)
                    if (hdr.length > 0) input.readFully(payload)

                    when (hdr.type) {
                        AudioProto.AUDIO -> {
                            expectedSeq?.let { exp ->
                                if (hdr.seq > exp) lost += (hdr.seq - exp).toInt()
                            }
                            expectedSeq = (hdr.seq + 1) and 0xFFFFFFFFL
                            jitter.push(payload)
                        }
                        AudioProto.PING -> {
                            sendFrame(out, AudioProto.PONG, payload, hdr.seq)
                            val now = System.currentTimeMillis()
                            if (now - lastStatsAt >= 1_000) {
                                lastStatsAt = now
                                val statsJson = AudioProto.json.encodeToString(
                                    AudioClientStats.serializer(),
                                    AudioClientStats(jitter.bufferedMs, jitter.underruns, lost, currentSpeed)
                                )
                                sendFrame(out, AudioProto.STATS, statsJson.toByteArray(Charsets.UTF_8), 0)
                            }
                        }
                        AudioProto.BYE -> break
                    }
                }
            } finally {
                running.set(false)
                playbackThread.interrupt()
                playbackThread.join(500)
                activeSocket = null
            }
        }
    }

    private fun sendFrame(out: OutputStream, type: Byte, payload: ByteArray, seq: Long) {
        val hdr = AudioProto.encodeHeader(type, 0, payload.size, seq)
        synchronized(writeLock) {
            out.write(hdr)
            if (payload.isNotEmpty()) out.write(payload)
            out.flush()
        }
    }

    private fun readLine(input: DataInputStream): String? {
        val baos = ByteArrayOutputStream()
        while (true) {
            val b = input.read()
            if (b == -1) return if (baos.size() == 0) null else baos.toString(Charsets.UTF_8.name())
            if (b == '\n'.code) return baos.toString(Charsets.UTF_8.name())
            if (baos.size() > 8192) error("Line too long")
            baos.write(b)
        }
    }
}
