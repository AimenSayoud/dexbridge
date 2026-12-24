package com.aymen.dexbridge.android.audio

import android.content.Context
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

private const val TAG = "GalaxDeckAudioClient"

sealed interface AudioPlaybackState {
    data object Idle : AudioPlaybackState
    data class Connecting(val host: String, val isUSB: Boolean = false) : AudioPlaybackState
    data class Playing(
        val host: String,
        val bufferMs: Int,
        val lost: Int,
        val isUSB: Boolean = false,
        val mode: AudioStreamMode = AudioStreamMode()
    ) : AudioPlaybackState
    data class Error(val message: String) : AudioPlaybackState
}

/**
 * Full-duplex Tethertone-compatible audio client on TCP :47896.
 * - Races USB (`127.0.0.1` via `adb reverse`) against Wi-Fi automatically.
 * - Downlink: plays Mac audio (BlackHole 2ch / ScreenCaptureKit / Mac Mic) via AudioTrackSink.
 * - Uplink: streams Phone Mic (with AcousticEchoCanceler when playing) or Playback capture to Mac.
 */
class AudioStreamClient(
    private val scope: CoroutineScope,
    private val appContext: Context? = null
) {
    private val _state = MutableStateFlow<AudioPlaybackState>(AudioPlaybackState.Idle)
    val state: StateFlow<AudioPlaybackState> = _state.asStateFlow()

    private val _mode = MutableStateFlow(AudioStreamMode())
    val mode: StateFlow<AudioStreamMode> = _mode.asStateFlow()

    private val uplinkProvider by lazy { appContext?.let { AndroidUplinkProvider(it) } }

    private var job: Job? = null
    private var activeSocket: Socket? = null
    private var activeOut: OutputStream? = null
    private var activeServerDuplex = false
    private var uplinkThread: Thread? = null
    private val uplinkRunning = AtomicBoolean(false)
    private val writeLock = Any()

    fun start(host: String, token: String, port: Int = AudioProto.PORT, preferUSB: Boolean = true) {
        stop()
        job = scope.launch(Dispatchers.IO) {
            var backoffMs = 1_500L
            while (isActive) {
                val candidates = buildList {
                    if (preferUSB) add("127.0.0.1" to true)
                    if (host.isNotBlank() && host != "127.0.0.1") add(host to false)
                }
                var lastErr: String? = null
                for ((candidateHost, isUSB) in candidates) {
                    if (!isActive) break
                    _state.value = AudioPlaybackState.Connecting(candidateHost, isUSB)
                    try {
                        runSession(candidateHost, port, token, isUSB)
                        backoffMs = 1_500L
                        lastErr = null
                        break
                    } catch (t: Throwable) {
                        lastErr = t.message ?: "Audio stream failed"
                        if (!isUSB) {
                            Log.w(TAG, "Audio error ($candidateHost): $lastErr")
                        }
                    }
                }
                if (!isActive) break
                if (lastErr != null) {
                    _state.value = AudioPlaybackState.Error(lastErr)
                }
                delay(backoffMs)
                backoffMs = (backoffMs * 2).coerceAtMost(8_000L)
            }
        }
    }

    fun requestMode(newMode: AudioStreamMode) {
        _mode.value = newMode
        val out = activeOut
        if (out != null && activeServerDuplex) {
            applyModeAndReport(newMode, out)
        }
    }

    fun stop() {
        stopUplink()
        job?.cancel()
        job = null
        activeServerDuplex = false
        activeOut = null
        runCatching { activeSocket?.close() }
        activeSocket = null
        _state.value = AudioPlaybackState.Idle
    }

    private fun runSession(host: String, port: Int, token: String, isUSB: Boolean) {
        Socket().use { socket ->
            activeSocket = socket
            socket.tcpNoDelay = true
            socket.soTimeout = 6_000
            socket.connect(InetSocketAddress(host, port), if (isUSB) 600 else 3_500)

            val out = socket.getOutputStream()
            activeOut = out
            val input = DataInputStream(BufferedInputStream(socket.getInputStream(), 16_384))

            val hello = AudioProto.json.encodeToString(
                AudioHello.serializer(),
                AudioHello(
                    token = token,
                    name = "${Build.MANUFACTURER} ${Build.MODEL}",
                    caps = listOf(AudioProto.CAP_DUPLEX)
                )
            ) + "\n"
            synchronized(writeLock) {
                out.write(hello.toByteArray(Charsets.UTF_8))
                out.flush()
            }

            val welcomeLine = readLine(input) ?: error("Server closed before WELCOME")
            val welcome = AudioProto.json.decodeFromString(AudioWelcome.serializer(), welcomeLine)
            if (!welcome.ok) error(welcome.err ?: "Rejected by Mac")
            activeServerDuplex = true

            val targetMs = if (isUSB) 40 else 90
            val jitter = JitterBuffer(welcome.rate, welcome.ch, targetMs = targetMs, maxMs = 240)
            val sink = AudioTrackSink(welcome.rate, welcome.ch, targetMs = targetMs)
            val running = AtomicBoolean(true)
            var expectedSeq: Long? = null
            var lost = 0
            var currentSpeed = 1.0

            val playbackThread = Thread({
                sink.onPlaybackThread()
                try {
                    while (running.get() && jitter.bufferedMs < jitter.targetMs) {
                        Thread.sleep(5)
                    }
                    if (!running.get()) return@Thread
                    jitter.trimTo(jitter.targetMs + 20, countAsOverrun = false)
                    sink.start()

                    val writeBuf = ByteArray(sink.bytesPerWrite)
                    var tick = 0
                    while (running.get()) {
                        if (!_mode.value.down) {
                            Thread.sleep(15)
                            continue
                        }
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
                            _state.value = AudioPlaybackState.Playing(host, jitter.bufferedMs, lost, isUSB, _mode.value)
                        }
                    }
                } catch (_: InterruptedException) {
                } finally {
                    sink.stop()
                }
            }, "GalaxDeckAudioPlayback").apply { start() }

            applyModeAndReport(_mode.value, out)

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
                        AudioProto.CONTROL -> {
                            handleControl(payload, out)
                        }
                        AudioProto.BYE -> break
                    }
                }
            } finally {
                stopUplink()
                running.set(false)
                playbackThread.interrupt()
                playbackThread.join(500)
                activeOut = null
                activeServerDuplex = false
                activeSocket = null
            }
        }
    }

    private fun handleControl(payload: ByteArray, out: OutputStream) {
        val msg = runCatching {
            AudioProto.json.decodeFromString(AudioControlMessage.serializer(), payload.decodeToString())
        }.getOrNull() ?: return

        if (msg.t == AudioControlMessage.KIND_SET_MODE) {
            val requested = AudioStreamMode(
                down = msg.down ?: _mode.value.down,
                up = UpSource.fromWire(msg.up)
            )
            applyModeAndReport(requested, out)
        }
    }

    private fun applyModeAndReport(requested: AudioStreamMode, out: OutputStream) {
        stopUplink()
        if (requested.up == UpSource.OFF) {
            _mode.value = requested
            sendControl(out, AudioControlMessage(t = AudioControlMessage.KIND_MODE, down = requested.down, up = "off"))
            return
        }
        val provider = uplinkProvider
        if (provider == null) {
            sendControl(out, AudioControlMessage(t = AudioControlMessage.KIND_REFUSED, reason = "Phone audio uplink unavailable."))
            val fallback = requested.copy(up = UpSource.OFF)
            _mode.value = fallback
            sendControl(out, AudioControlMessage(t = AudioControlMessage.KIND_MODE, down = fallback.down, up = "off"))
            return
        }
        when (val result = provider.open(requested.up, alsoPlaying = requested.down)) {
            is UplinkResult.Unavailable -> {
                sendControl(out, AudioControlMessage(t = AudioControlMessage.KIND_REFUSED, reason = result.reason))
                val fallback = requested.copy(up = UpSource.OFF)
                _mode.value = fallback
                sendControl(out, AudioControlMessage(t = AudioControlMessage.KIND_MODE, down = fallback.down, up = "off"))
            }
            is UplinkResult.Opened -> {
                _mode.value = requested
                sendControl(
                    out,
                    AudioControlMessage(
                        t = AudioControlMessage.KIND_MODE,
                        down = requested.down,
                        up = requested.up.wire,
                        upRate = result.source.sampleRate,
                        upCh = result.source.channels
                    )
                )
                startUplink(result.source, out)
            }
        }
    }

    private fun startUplink(source: UplinkSource, out: OutputStream) {
        uplinkRunning.set(true)
        uplinkThread = Thread({
            var seq = 0L
            val blockBytes = source.sampleRate / 100 * source.channels * 2 // 10 ms
            val buf = ByteArray(blockBytes)
            try {
                source.start()
                while (uplinkRunning.get()) {
                    val read = source.read(buf, 0, buf.size)
                    if (read <= 0) continue
                    val payload = if (read == buf.size) buf else buf.copyOf(read)
                    sendFrame(out, AudioProto.AUDIO, payload, seq)
                    seq = (seq + 1) and 0xFFFFFFFFL
                }
            } catch (t: Throwable) {
                Log.w(TAG, "Uplink stopped: ${t.message}")
            } finally {
                runCatching { source.stop() }
            }
        }, "GalaxDeckAudioUplink").apply { start() }
    }

    private fun stopUplink() {
        uplinkRunning.set(false)
        uplinkThread?.interrupt()
        uplinkThread?.join(300)
        uplinkThread = null
    }

    private fun sendControl(out: OutputStream, msg: AudioControlMessage) {
        val data = AudioProto.json.encodeToString(AudioControlMessage.serializer(), msg).toByteArray(Charsets.UTF_8)
        runCatching { sendFrame(out, AudioProto.CONTROL, data, 0) }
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
