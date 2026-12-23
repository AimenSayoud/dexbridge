import Foundation
import Network

/// Raw TCP server on port 47896 streaming Mac PCM audio to the Android companion
/// without needing ADB or scrcpy.
final class AudioBridgeServer: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.aymen.galaxdeck.audio-server")
    private var listener: NWListener?
    private var sessions: [ObjectIdentifier: AudioClientSession] = [:]

    private let tokenProvider: @Sendable () -> String
    private let serverName: String
    let format: AudioStreamFormat

    var onClientsChanged: (@Sendable ([AudioClientSnapshot]) -> Void)?
    var onError: (@Sendable (String) -> Void)?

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
        session.onClosed = { [weak self] in
            guard let self else { return }
            self.sessions.removeValue(forKey: ObjectIdentifier(connection))
            self.publishClients()
        }
        session.start()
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

    private(set) var authorized = false
    private(set) var snapshot = AudioClientSnapshot(
        name: "Phone",
        rttMs: 0,
        bufferMs: 0,
        underruns: 0,
        lost: 0,
        speed: 1.0
    )

    var onReady: (() -> Void)?
    var onUpdate: (() -> Void)?
    var onClosed: (() -> Void)?

    init(
        connection: NWConnection,
        queue: DispatchQueue,
        token: String,
        format: AudioStreamFormat,
        serverName: String
    ) {
        self.connection = connection
        self.queue = queue
        self.token = token
        self.format = format
        self.serverName = serverName
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            if case .failed = state { self?.teardown() }
            else if case .cancelled = state { self?.teardown() }
        }
        connection.start(queue: queue)
        readHandshake()
        queue.asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let self, !self.authorized else { return }
            self.close()
        }
    }

    func enqueue(_ pcm: Data) {
        guard authorized else { return }
        if pending.count >= maxQueued {
            pending.removeFirst()
        }
        pending.append(pcm)
        pump()
    }

    func close() {
        teardown()
        connection.cancel()
    }

    private func teardown() {
        pingTimer?.cancel()
        pingTimer = nil
        pending.removeAll()
        if authorized {
            authorized = false
        }
        onClosed?()
        onClosed = nil
        onReady = nil
        onUpdate = nil
    }

    private func readHandshake() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                self.handshakeBuffer.append(data)
                if self.handshakeBuffer.count > 8192 {
                    self.reject("hello too large")
                    return
                }
                if let newline = self.handshakeBuffer.firstIndex(of: 0x0A) {
                    let line = Data(self.handshakeBuffer[..<newline])
                    self.handshakeBuffer.removeSubrange(...newline)
                    self.handleHello(line)
                    return
                }
            }
            if isComplete || error != nil {
                self.teardown()
                return
            }
            self.readHandshake()
        }
    }

    private func handleHello(_ line: Data) {
        guard let hello = try? JSONDecoder().decode(AudioHello.self, from: line),
              hello.v == AudioProto.version,
              Self.constantTimeEquals(hello.token, token) else {
            reject("unauthorized")
            return
        }

        authorized = true
        snapshot.name = String(hello.name.prefix(48))

        let welcome = AudioWelcome(
            v: AudioProto.version,
            ok: true,
            rate: format.sampleRate,
            ch: format.channels,
            fmt: "pcm_s16le",
            block: format.blockFrames,
            name: serverName,
            caps: nil,
            src: format.content
        )
        guard var payload = try? JSONEncoder().encode(welcome) else {
            reject("internal error")
            return
        }
        payload.append(0x0A)
        connection.send(content: payload, completion: .contentProcessed { _ in })

        startPings()
        readFrames()
        onReady?()
    }

    private func reject(_ reason: String) {
        var payload = (try? JSONEncoder().encode(AudioWelcome.reject(reason))) ?? Data()
        payload.append(0x0A)
        connection.send(content: payload, completion: .contentProcessed { [weak self] _ in
            self?.close()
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
            if error != nil {
                self.teardown()
            } else {
                self.pump()
            }
        })
    }

    private func startPings() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 1, repeating: 1)
        timer.setEventHandler { [weak self] in
            guard let self, self.authorized else { return }
            let packet = AudioProto.frame(
                type: AudioProto.ping,
                payload: AudioProto.putU64BE(AudioProto.monotonicMicros()),
                seq: self.pingSeq
            )
            self.pingSeq &+= 1
            self.connection.send(content: packet, completion: .contentProcessed { _ in })
        }
        timer.resume()
        pingTimer = timer
    }

    private func readFrames() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                self.readBuffer.append(data)
                self.drainFrames()
            }
            if isComplete || error != nil {
                self.teardown()
                return
            }
            self.readFrames()
        }
    }

    private func drainFrames() {
        while readBuffer.count >= AudioProto.headerSize {
            guard let hdr = AudioProto.decodeHeader(readBuffer),
                  readBuffer.count >= AudioProto.headerSize + hdr.length else {
                return
            }
            let payload = Data(readBuffer.subdata(in: AudioProto.headerSize..<(AudioProto.headerSize + hdr.length)))
            readBuffer.removeFirst(AudioProto.headerSize + hdr.length)
            handleFrame(type: hdr.type, payload: payload)
        }
    }

    private func handleFrame(type: UInt8, payload: Data) {
        switch type {
        case AudioProto.pong:
            guard payload.count == 8 else { return }
            var sent: UInt64 = 0
            for b in payload { sent = (sent << 8) | UInt64(b) }
            let now = AudioProto.monotonicMicros()
            if now >= sent {
                snapshot.rttMs = Double(now - sent) / 1000.0
                onUpdate?()
            }
        case AudioProto.stats:
            if let stats = try? JSONDecoder().decode(AudioClientStats.self, from: payload) {
                snapshot.bufferMs = stats.bufMs
                snapshot.underruns = stats.under
                snapshot.lost = stats.lost
                snapshot.speed = stats.speed
                onUpdate?()
            }
        case AudioProto.bye:
            close()
        default:
            break
        }
    }

    private static func constantTimeEquals(_ a: String, _ b: String) -> Bool {
        let aBytes = Array(a.utf8)
        let bBytes = Array(b.utf8)
        guard aBytes.count == bBytes.count else { return false }
        var diff: UInt8 = 0
        for i in aBytes.indices { diff |= aBytes[i] ^ bBytes[i] }
        return diff == 0
    }
}
