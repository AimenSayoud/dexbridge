import Darwin
import Foundation
import Network
import Security

enum CompanionTransport: String, Sendable {
    case wifi = "Wi-Fi"
    case tunnel = "Cloudflare"
}

enum CompanionIncomingEvent: Sendable {
    case connected(deviceName: String, model: String, transport: CompanionTransport)
    case disconnected
    case rejected(reason: String)
    case telemetry(battery: Int, charging: Bool, tempC: Double)
    case notification(appName: String, title: String, text: String, otpCode: String?, key: String)
    case sharePayload(kind: String, content: String, title: String?)
    case macCommand(command: String, argument: String?)
    case nowPlaying(title: String, artist: String, source: String, isPlaying: Bool)
}

final class CompanionServerService: @unchecked Sendable {
    static let port: UInt16 = 47892
    private static let tokenDefaultsKey = "GalaxDeck.CompanionPairingToken.v1"

    private let queue = DispatchQueue(label: "com.aymen.galaxdeck.companion-server")
    private var listener: NWListener?
    private var activeConnection: NWConnection?
    private var activeTransport: CompanionTransport?
    private var pendingDisconnectWorkItem: DispatchWorkItem?
    private var heartbeatTimer: DispatchSourceTimer?
    private var lastSeenAt: Date = .distantPast
    private var isAuthenticated = false
    private(set) var pairingToken: String
    var onEvent: (@Sendable (CompanionIncomingEvent) -> Void)?

    init() {
        if let saved = UserDefaults.standard.string(forKey: Self.tokenDefaultsKey), !saved.isEmpty {
            self.pairingToken = saved
        } else {
            let fresh = Self.generateRandomToken()
            UserDefaults.standard.set(fresh, forKey: Self.tokenDefaultsKey)
            self.pairingToken = fresh
        }
    }

    func regenerateToken() -> String {
        let fresh = Self.generateRandomToken()
        UserDefaults.standard.set(fresh, forKey: Self.tokenDefaultsKey)
        pairingToken = fresh
        pendingDisconnectWorkItem?.cancel()
        pendingDisconnectWorkItem = nil
        activeConnection?.cancel()
        activeConnection = nil
        activeTransport = nil
        isAuthenticated = false
        return fresh
    }

    func start() {
        guard listener == nil else { return }

        let wsOptions = NWProtocolWebSocket.Options()
        wsOptions.autoReplyPing = true

        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        parameters.defaultProtocolStack.applicationProtocols.insert(wsOptions, at: 0)

        guard let nwPort = NWEndpoint.Port(rawValue: Self.port),
              let newListener = try? NWListener(using: parameters, on: nwPort) else {
            return
        }

        let hostName = Host.current().localizedName ?? "MacBook"
        newListener.service = NWListener.Service(name: hostName, type: "_galaxdeck._tcp")

        newListener.newConnectionHandler = { [weak self] connection in
            self?.handleNewConnection(connection)
        }

        newListener.start(queue: queue)
        listener = newListener
    }

    func stop() {
        stopHeartbeat()
        pendingDisconnectWorkItem?.cancel()
        pendingDisconnectWorkItem = nil
        activeConnection?.cancel()
        activeConnection = nil
        activeTransport = nil
        listener?.cancel()
        listener = nil
        isAuthenticated = false
    }

    private func startHeartbeat() {
        stopHeartbeat()
        lastSeenAt = Date()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 5.0, repeating: 5.0)
        timer.setEventHandler { [weak self] in
            guard let self, self.isAuthenticated, let connection = self.activeConnection else { return }
            if Date().timeIntervalSince(self.lastSeenAt) > 13.0 {
                // Dead half-open socket (e.g. phone switched from hotspot to 5G without TCP FIN).
                self.stopHeartbeat()
                self.activeConnection = nil
                self.activeTransport = nil
                self.isAuthenticated = false
                connection.cancel()
                self.onEvent?(.disconnected)
                return
            }
            let metadata = NWProtocolWebSocket.Metadata(opcode: .ping)
            let context = NWConnection.ContentContext(identifier: "ws-ping", metadata: [metadata])
            connection.send(content: Data(), contentContext: context, isComplete: true, completion: .contentProcessed { _ in })
        }
        timer.resume()
        heartbeatTimer = timer
    }

    private func stopHeartbeat() {
        heartbeatTimer?.cancel()
        heartbeatTimer = nil
    }

    func sendNotificationAction(key: String, action: String, replyText: String? = nil) {
        var payload: [String: Any] = [
            "type": "notification_action",
            "key": key,
            "action": action
        ]
        if let replyText {
            payload["replyText"] = replyText
        }
        sendJSONObject(payload)
    }

    func sendSharePayload(kind: String, content: String) {
        sendJSONObject([
            "type": "share_payload",
            "kind": kind,
            "content": content
        ])
    }

    func sendNowPlaying(title: String, artist: String, source: String, isPlaying: Bool) {
        sendJSONObject([
            "type": "now_playing",
            "title": title,
            "artist": artist,
            "source": source,
            "isPlaying": isPlaying
        ])
    }

    func sendMacTelemetry(_ snapshot: MacTelemetrySnapshot) {
        sendJSONObject([
            "type": "mac_telemetry",
            "cpuPercent": snapshot.cpuPercent,
            "ramPercent": snapshot.ramPercent,
            "ramUsedGb": snapshot.ramUsedGb,
            "ramTotalGb": snapshot.ramTotalGb,
            "batteryPercent": snapshot.batteryPercent,
            "isCharging": snapshot.isCharging,
            "activeDisplay": snapshot.activeDisplay
        ])
    }

    func sendFileReceived(name: String, remotePath: String, isDirectory: Bool) {
        sendJSONObject([
            "type": "file_received",
            "name": name,
            "remotePath": remotePath,
            "isDirectory": isDirectory,
            "timestampMs": Int64(Date().timeIntervalSince1970 * 1000)
        ])
    }

    /// Tells the phone a file is ready; the phone pulls it from BinaryDropServer (no ADB).
    func sendFileOffer(offerId: String, name: String, size: Int64, mimeType: String) {
        sendJSONObject([
            "type": "file_offer",
            "offerId": offerId,
            "name": name,
            "size": size,
            "mimeType": mimeType
        ])
    }

    /// Tells the phone to start/stop pulling Mac system audio from AudioBridgeServer (no ADB).
    func sendMacAudioStream(enabled: Bool, port: UInt16 = AudioProto.port) {
        sendJSONObject([
            "type": "mac_audio_stream",
            "enabled": enabled,
            "port": Int(port)
        ])
    }

    private func sendJSONObject(_ object: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: object) else { return }
        queue.async { [weak self] in
            guard let self,
                  self.isAuthenticated,
                  let connection = self.activeConnection else {
                return
            }
            let metadata = NWProtocolWebSocket.Metadata(opcode: .text)
            let context = NWConnection.ContentContext(identifier: "ws-text", metadata: [metadata])
            connection.send(content: data, contentContext: context, isComplete: true, completion: .contentProcessed { _ in })
        }
    }

    func buildPairingURI(tunnelURL: String? = nil) -> String? {
        let localIP = Self.localWiFiIPv4()
        let hasTunnel = tunnelURL.map { !$0.isEmpty } ?? false
        guard localIP != nil || hasTunnel else { return nil }
        let ip = localIP ?? ""
        let name = (Host.current().localizedName ?? "MacBook")
            .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "MacBook"
        var uri = "galaxdeck://pair?h=\(ip)&p=\(Self.port)&t=\(pairingToken)&n=\(name)"
        if let tunnelURL, !tunnelURL.isEmpty,
           let encoded = tunnelURL.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
            uri += "&w=\(encoded)"
        }
        return uri
    }

    static func localWiFiIPv4(interfaceName: String = "en0") -> String? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        var ptr: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let current = ptr {
            let name = String(cString: current.pointee.ifa_name)
            if name == interfaceName,
               let addr = current.pointee.ifa_addr,
               addr.pointee.sa_family == UInt8(AF_INET) {
                var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(
                    addr,
                    socklen_t(addr.pointee.sa_len),
                    &hostname,
                    socklen_t(hostname.count),
                    nil,
                    0,
                    NI_NUMERICHOST
                ) == 0 {
                    let end = hostname.firstIndex(of: 0) ?? hostname.endIndex
                    let ip = String(decoding: hostname[..<end].map { UInt8(bitPattern: $0) }, as: UTF8.self)
                    if !ip.isEmpty && !ip.hasPrefix("127.") {
                        return ip
                    }
                }
            }
            ptr = current.pointee.ifa_next
        }
        return nil
    }

    private func handleNewConnection(_ connection: NWConnection) {
        // Keep any existing authenticated session alive until this candidate authenticates.
        // Priority is enforced on `hello` (Wi-Fi always wins over Cloudflare).
        connection.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                self.receiveNextMessage(on: connection)
            case .failed, .cancelled:
                // Only schedule disconnect if this is still the active connection.
                guard self.activeConnection === connection else { return }
                self.stopHeartbeat()
                self.activeConnection = nil
                self.activeTransport = nil
                self.isAuthenticated = false
                self.scheduleDisconnectNotification()
            default:
                break
            }
        }
        connection.start(queue: queue)
    }

    private func scheduleDisconnectNotification() {
        pendingDisconnectWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.activeConnection == nil, !self.isAuthenticated else { return }
            self.pendingDisconnectWorkItem = nil
            self.onEvent?(.disconnected)
        }
        pendingDisconnectWorkItem = work
        queue.asyncAfter(deadline: .now() + 1.5, execute: work)
    }

    private static func isLoopback(endpoint: NWEndpoint) -> Bool {
        if case .hostPort(let host, _) = endpoint {
            let text = "\(host)".lowercased()
            return text.hasPrefix("127.") || text == "::1" || text == "::ffff:127.0.0.1" || text == "localhost"
        }
        return false
    }

    private func receiveNextMessage(on connection: NWConnection) {
        connection.receiveMessage { [weak self] data, context, _, error in
            guard let self else { return }
            if self.activeConnection === connection {
                self.lastSeenAt = Date()
            }
            if let data, !data.isEmpty {
                let isText = (context?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata)?.opcode == .text
                if isText || String(data: data, encoding: .utf8) != nil {
                    self.processIncomingJSON(data, on: connection)
                }
            }
            if error == nil {
                self.receiveNextMessage(on: connection)
            }
        }
    }

    private func processIncomingJSON(_ data: Data, on connection: NWConnection) {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = obj["type"] as? String else {
            return
        }

        if type == "hello" {
            let token = obj["pairingToken"] as? String ?? ""
            guard constantTimeEquals(token, pairingToken) else {
                onEvent?(.rejected(reason: "Invalid QR pairing token"))
                connection.cancel()
                return
            }
            let deviceName = obj["deviceName"] as? String ?? "Android"
            let model = obj["model"] as? String ?? "Samsung"
            let declaredTransport = (obj["transport"] as? String)?.lowercased()
            let isTunnel = (declaredTransport == "tunnel") || Self.isLoopback(endpoint: connection.endpoint)
            let newTransport: CompanionTransport = isTunnel ? .tunnel : .wifi

            // Strict priority: never let a lower-priority Cloudflare socket replace a live Wi-Fi session.
            if activeConnection != nil, activeConnection !== connection, isAuthenticated,
               activeTransport == .wifi, newTransport == .tunnel {
                connection.cancel()
                return
            }

            let wasSameLink = isAuthenticated && activeTransport == newTransport && activeConnection !== nil
            pendingDisconnectWorkItem?.cancel()
            pendingDisconnectWorkItem = nil

            let previous = activeConnection
            activeConnection = connection
            activeTransport = newTransport
            isAuthenticated = true
            startHeartbeat()
            if previous !== connection {
                previous?.cancel()
            }

            if !wasSameLink {
                onEvent?(.connected(deviceName: deviceName, model: model, transport: newTransport))
            }
            return
        }

        guard isAuthenticated, activeConnection === connection else {
            connection.cancel()
            return
        }

        switch type {
        case "telemetry":
            if let bat = obj["batteryPercent"] as? Int,
               let charging = obj["isCharging"] as? Bool,
               let temp = obj["temperatureCelsius"] as? Double {
                onEvent?(.telemetry(battery: bat, charging: charging, tempC: temp))
            }
        case "notification":
            let appName = obj["appName"] as? String ?? "Phone"
            let title = obj["title"] as? String ?? ""
            let text = obj["text"] as? String ?? ""
            let otp = obj["otpCode"] as? String
            let key = obj["key"] as? String ?? UUID().uuidString
            onEvent?(.notification(appName: appName, title: title, text: text, otpCode: otp, key: key))
        case "share_payload":
            let kind = obj["kind"] as? String ?? "TEXT"
            let content = obj["content"] as? String ?? ""
            let title = obj["title"] as? String
            onEvent?(.sharePayload(kind: kind, content: content, title: title))
        case "mac_command":
            if let cmd = obj["command"] as? String {
                let arg = obj["argument"] as? String
                onEvent?(.macCommand(command: cmd, argument: arg))
            }
        case "now_playing":
            let title = obj["title"] as? String ?? ""
            let artist = obj["artist"] as? String ?? ""
            let source = obj["source"] as? String ?? "Phone"
            let playing = obj["isPlaying"] as? Bool ?? false
            onEvent?(.nowPlaying(title: title, artist: artist, source: source, isPlaying: playing))
        case "trackpad":
            let action = obj["action"] as? String ?? "MOVE"
            let dx = (obj["dx"] as? NSNumber)?.doubleValue ?? 0
            let dy = (obj["dy"] as? NSNumber)?.doubleValue ?? 0
            let scrollY = (obj["scrollY"] as? NSNumber)?.doubleValue ?? 0
            let scrollX = (obj["scrollX"] as? NSNumber)?.doubleValue ?? 0
            TrackpadInjectorService.handle(action: action, dx: dx, dy: dy, scrollY: scrollY, scrollX: scrollX)
        case "keyboard_input":
            let text = obj["text"] as? String
            let key = obj["key"] as? String
            TrackpadInjectorService.handleKeyboard(text: text, key: key)
        default:
            break
        }
    }

    private func constantTimeEquals(_ a: String, _ b: String) -> Bool {
        let aBytes = Array(a.utf8)
        let bBytes = Array(b.utf8)
        guard aBytes.count == bBytes.count else { return false }
        var diff: UInt8 = 0
        for i in aBytes.indices {
            diff |= aBytes[i] ^ bBytes[i]
        }
        return diff == 0
    }

    private static func generateRandomToken() -> String {
        var bytes = [UInt8](repeating: 0, count: 24)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
