import Foundation
import Network

/// Duplex TCP audio server on port 47896 (Tethertone protocol v1 + CONTROL frames).
/// Supports:
/// - Downlink: Mac -> Phone (BlackHole 2ch, ScreenCaptureKit, Mac Mic, or Test Tone)
/// - Uplink: Phone -> Mac (Phone Mic or Phone Playback Capture) with single-owner & loop-guard
/// - USB (`adb reverse`) or Wi-Fi with TCP_NODELAY enabled on `transportProtocol`.
final class AudioBridgeServer: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.aymen.galaxdeck.audio-server")
    private var listener: NWListener?
    private var sessions: [ObjectIdentifier: AudioClientSession] = [:]

    private let tokenProvider: @Sendable () -> String
    private let serverName: String
    var format: AudioStreamFormat

    private var upOwner: ObjectIdentifier?
    private var upBlockedReason: String?

    var onClientsChanged: (@Sendable ([AudioClientSnapshot]) -> Void)?
    var onError: (@Sendable (String) -> Void)?
    var onUpStreamStarted: (@Sendable (AudioUpStreamInfo) -> Void)?
    var onUpStreamStopped: (@Sendable () -> Void)?
    var onUpAudio: (@Sendable (Data) -> Void)?
    var onRefused: (@Sendable (String, String) -> Void)?

    init(
        tokenProvider: @escaping @Sendable () -> String,
        serverName: String = Host.current().localizedName ?? "MacBook",
        format: AudioStreamFormat = AudioStreamFormat()
    ) {
        self.tokenProvider = tokenProvider
        self.serverName = serverName
        self.format = format
    }

    func start(port: UInt16 = AudioProto.port) {
        guard listener == nil, let nwPort = NWEndpoint.Port(rawValue: port) else { return }

        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        if let tcp = parameters.defaultProtocolStack.transportProtocol as? NWProtocolTCP.Options {
            tcp.noDelay = true
        }

        guard let newListener = try? NWListener(using: parameters, on: nwPort) else {
            onError?("Could not start audio server on port \(port)")
            return
        }
        newListener.newConnectionHandler = { [weak self] conn in
            self?.accept(conn)
        }
        newListener.stateUpdateHandler = { [weak self] state in
            if case .failed(let err) = state {
                self?.onError?("Audio server failed: \(err.localizedDescription)")
            }
        }
        newListener.start(queue: queue)
        listener = newListener
    }

    func stop() {
        queue.sync {
            for session in sessions.values { session.close() }
            sessions.removeAll()
            upOwner = nil
        }
        listener?.cancel()
        listener = nil
        publishClients()
    }

    func broadcast(_ pcm: Data) {
        queue.async { [weak self] in
            guard let self else { return }
            for session in self.sessions.values {
                session.enqueue(pcm)
            }
        }
    }

    func setUpBlockedReason(_ reason: String?) {
        queue.async { [weak self] in
            guard let self else { return }
            self.upBlockedReason = reason
            if let reason, let owner = self.upOwner, let session = self.sessions[owner] {
                session.sendControl(.refused(reason))
                var downgraded = session.snapshot.mode
                downgraded.up = .off
                session.sendControl(.setMode(downgraded))
                self.releaseUpStream()
            }
        }
    }

    func requestMode(_ mode: AudioStreamMode, for clientID: ObjectIdentifier? = nil) {
        queue.async { [weak self] in
            guard let self else { return }
            let target = clientID.flatMap { self.sessions[$0] }
                ?? self.sessions.values.first(where: { $0.authorized && $0.duplex })
            guard let target else { return }
            if mode.up != .off, let reason = self.upBlockedReason {
                self.onRefused?(target.snapshot.name, reason)
                return
            }
            target.sendControl(.setMode(mode))
        }
    }

    private func accept(_ connection: NWConnection) {
        let session = AudioClientSession(
            connection: connection,
            queue: queue,
            token: tokenProvider(),
            format: format,
            serverName: serverName
        )
        sessions[ObjectIdentifier(connection)] = session
        session.onReady = { [weak self] in self?.publishClients() }
        session.onUpdate = { [weak self] in self?.publishClients() }
        session.onModeChanged = { [weak self] s in self?.handleModeChanged(s) }
        session.onUpAudio = { [weak self] s, pcm in
            guard let self, self.upOwner == s.snapshot.id else { return }
            self.onUpAudio?(pcm)
        }
        session.onRefused = { [weak self] s, reason in
            self?.onRefused?(s.snapshot.name, reason)
        }
        session.onClosed = { [weak self] in
            guard let self else { return }
            let id = ObjectIdentifier(connection)
            self.sessions.removeValue(forKey: id)
            if self.upOwner == id {
                self.releaseUpStream()
            }
            self.publishClients()
        }
        session.start()
    }

    private func handleModeChanged(_ session: AudioClientSession) {
        let mode = session.snapshot.mode
        let id = session.snapshot.id
        if mode.up == .off {
            if upOwner == id { releaseUpStream() }
            return
        }
        if let reason = upBlockedReason {
            session.sendControl(.refused(reason))
            var downgraded = mode
            downgraded.up = .off
            session.sendControl(.setMode(downgraded))
            return
        }
        if let current = upOwner, current != id {
            session.sendControl(.refused("Another device is already streaming audio to this Mac."))
            var downgraded = mode
            downgraded.up = .off
            session.sendControl(.setMode(downgraded))
            return
        }
        upOwner = id
        let fmt = session.upFormat ?? (rate: 48000, channels: mode.up == .mic ? 1 : 2)
        onUpStreamStarted?(
            AudioUpStreamInfo(
                deviceName: session.snapshot.name,
                source: mode.up,
                sampleRate: fmt.rate,
                channels: fmt.channels
            )
        )
    }

    private func releaseUpStream() {
        guard upOwner != nil else { return }
        upOwner = nil
        onUpStreamStopped?()
    }

    private func publishClients() {
        let list = sessions.values.filter(\.authorized).map(\.snapshot)
        onClientsChanged?(list)
    }
}

private final class AudioClientSession: @unchecked Sendable {
    private let connection: NWConnection
    private let queue: DispatchQueue
    private let token: String
    private let format: AudioStreamFormat
    private let serverName: String
    private let maxQueued = 24

    private var handshakeBuffer = Data()
    private var readBuffer = Data()
    private var pending: [Data] = []
    private var sending = false
    private var seq: UInt32 = 0
    private var pingSeq: UInt32 = 0
    private var pingTimer: DispatchSourceTimer?
    private var torndown = false

    private(set) var authorized = false
    private(set) var duplex = false
    private(set) var upFormat: (rate: Int, channels: Int)?
    private(set) var snapshot: AudioClientSnapshot

    var onReady: (() -> Void)?
    var onUpdate: (() -> Void)?
    var onClosed: (() -> Void)?
    var onModeChanged: ((AudioClientSession) -> Void)?
    var onUpAudio: ((AudioClientSession, Data) -> Void)?
    var onRefused: ((AudioClientSession, String) -> Void)?

    init(connection: NWConnection, queue: DispatchQueue, token: String, format: AudioStreamFormat, serverName: String) {
        self.connection = connection
        self.queue = queue
        self.token = token
        self.format = format
        self.serverName = serverName
        let isUSB: Bool
        if case .hostPort(let host, _) = connection.endpoint {
            let text = "\(host)".lowercased()
            isUSB = text.hasPrefix("127.") || text == "::1" || text == "::ffff:127.0.0.1"
        } else {
            isUSB = false
        }
        self.snapshot = AudioClientSnapshot(
            id: ObjectIdentifier(connection),
            name: "Phone",
            rttMs: 0,
            bufferMs: 0,
            underruns: 0,
            lost: 0,
            speed: 1.0,
            duplex: false,
            mode: AudioStreamMode(),
            isUSB: isUSB
        )
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            if case .failed = state { self?.teardown() }
            if case .cancelled = state { self?.teardown() }
        }
        connection.start(queue: queue)
        readHandshake()
        queue.asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let self, !self.authorized else { return }
            self.close()
        }
    }

    func close() {
        queue.async { [weak self] in self?.teardown() }
    }

    func enqueue(_ pcm: Data) {
        queue.async { [weak self] in
            guard let self, self.authorized else { return }
            if self.duplex && !self.snapshot.mode.down { return }
            if self.pending.count >= self.maxQueued {
                self.pending.removeFirst()
            }
            self.pending.append(pcm)
            self.pump()
        }
    }

    func sendControl(_ message: AudioControlMessage) {
        queue.async { [weak self] in
            guard let self, self.authorized, self.duplex,
                  let payload = try? JSONEncoder().encode(message) else { return }
            let packet = AudioProto.frame(type: AudioProto.control, payload: payload, seq: 0)
            self.connection.send(content: packet, completion: .contentProcessed { _ in })
        }
    }

    private func readHandshake() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                self.handshakeBuffer.append(data)
                if self.handshakeBuffer.count > 8192 {
                    self.reject("hello too large"); return
                }
                if let nl = self.handshakeBuffer.firstIndex(of: 0x0A) {
                    let line = self.handshakeBuffer[..<nl]
                    self.handshakeBuffer.removeSubrange(...nl)
                    self.handleHello(Data(line))
                    return
                }
            }
            if isComplete || error != nil { self.teardown(); return }
            self.readHandshake()
        }
    }

    private func handleHello(_ line: Data) {
        guard let hello = try? JSONDecoder().decode(AudioHello.self, from: line) else {
            reject("malformed hello"); return
        }
        guard hello.v == AudioProto.version else {
            reject("unsupported protocol version"); return
        }
        guard constantTimeEquals(hello.token, token) else {
            reject("invalid pairing token"); return
        }

        authorized = true
        duplex = hello.caps?.contains(AudioProto.capDuplex) == true
        snapshot.name = hello.name
        snapshot.duplex = duplex

        let welcome = AudioWelcome(
            v: AudioProto.version,
            ok: true,
            rate: format.sampleRate,
            ch: format.channels,
            fmt: "pcm_s16le",
            block: format.blockFrames,
            name: serverName,
            caps: [AudioProto.capDuplex],
            src: format.content
        )
        var payload = (try? JSONEncoder().encode(welcome)) ?? Data()
        payload.append(0x0A)
        connection.send(content: payload, completion: .contentProcessed { [weak self] error in
            if error != nil { self?.teardown() }
        })

        startPings()
        if !handshakeBuffer.isEmpty {
            readBuffer.append(handshakeBuffer)
            handshakeBuffer.removeAll()
            drainFrames()
        }
        readFrames()
        onReady?()
    }

    private func reject(_ reason: String) {
        var payload = (try? JSONEncoder().encode(AudioWelcome.reject(reason))) ?? Data()
        payload.append(0x0A)
        connection.send(content: payload, completion: .contentProcessed { [weak self] _ in
            self?.teardown()
        })
    }

    private func pump() {
        guard !sending, !pending.isEmpty else { return }
        let payload = pending.removeFirst()
        sending = true
        let packet = AudioProto.frame(type: AudioProto.audio, payload: payload, seq: seq)
        seq &+= 1
        connection.send(content: packet, completion: .contentProcessed { [weak self] error in
            guard let self else { return }
            self.sending = false
            if error != nil { self.teardown(); return }
            self.pump()
        })
    }

    private func startPings() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 1, repeating: 1)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            self.pingSeq &+= 1
            let packet = AudioProto.frame(type: AudioProto.ping, payload: AudioProto.putU64BE(AudioProto.monotonicMicros()), seq: self.pingSeq)
            self.connection.send(content: packet, completion: .contentProcessed { _ in })
        }
        timer.resume()
        pingTimer = timer
    }

    private func readFrames() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16384) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                self.readBuffer.append(data)
                self.drainFrames()
            }
            if isComplete || error != nil { self.teardown(); return }
            self.readFrames()
        }
    }

    private func drainFrames() {
        var cursor = readBuffer.startIndex
        let end = readBuffer.endIndex
        while end - cursor >= AudioProto.headerSize {
            let headerSlice = readBuffer[cursor..<(cursor + AudioProto.headerSize)]
            guard let header = AudioProto.decodeHeader(Data(headerSlice)) else { break }
            let total = AudioProto.headerSize + header.length
            guard end - cursor >= total else { break }
            let payload = Data(readBuffer[(cursor + AudioProto.headerSize)..<(cursor + total)])
            cursor += total
            handle(type: header.type, payload: payload)
        }
        readBuffer = cursor == end ? Data() : Data(readBuffer[cursor..<end])
    }

    private func handle(type: UInt8, payload: Data) {
        switch type {
        case AudioProto.pong where payload.count == 8:
            var sent: UInt64 = 0
            for byte in payload { sent = (sent << 8) | UInt64(byte) }
            snapshot.rttMs = Double(AudioProto.monotonicMicros() &- sent) / 1000.0
            onUpdate?()
        case AudioProto.stats:
            if let stats = try? JSONDecoder().decode(AudioClientStats.self, from: payload) {
                snapshot.bufferMs = stats.bufMs
                snapshot.underruns = stats.under
                snapshot.lost = stats.lost
                snapshot.speed = stats.speed
                onUpdate?()
            }
        case AudioProto.bye:
            teardown()
        case AudioProto.control where duplex:
            handleControl(payload)
        case AudioProto.audio where duplex && snapshot.mode.up != .off:
            onUpAudio?(self, payload)
        default:
            break
        }
    }

    private func handleControl(_ payload: Data) {
        guard let msg = try? JSONDecoder().decode(AudioControlMessage.self, from: payload) else { return }
        switch msg.t {
        case AudioControlMessage.Kind.mode:
            let mode = msg.streamMode
            upFormat = mode.up == .off ? nil : (msg.upRate ?? 48000, msg.upCh ?? (mode.up == .mic ? 1 : 2))
            snapshot.mode = mode
            onModeChanged?(self)
            onUpdate?()
        case AudioControlMessage.Kind.refused:
            onRefused?(self, msg.reason ?? "The phone declined.")
        default:
            break
        }
    }

    private func teardown() {
        guard !torndown else { return }
        torndown = true
        pingTimer?.cancel()
        pingTimer = nil
        pending.removeAll()
        connection.cancel()
        onClosed?()
    }

    private func constantTimeEquals(_ a: String, _ b: String) -> Bool {
        let ab = Array(a.utf8), bb = Array(b.utf8)
        guard ab.count == bb.count else { return false }
        var diff: UInt8 = 0
        for i in ab.indices { diff |= ab[i] ^ bb[i] }
        return diff == 0
    }
}
