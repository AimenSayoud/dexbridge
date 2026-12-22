import Foundation
import Network
import Security

final class MCPServerService: @unchecked Sendable {
    static let port: UInt16 = 47894
    private static let tokenDefaultsKey = "GalaxDeck.MCPAuthToken.v1"

    private let queue = DispatchQueue(label: "com.aymen.galaxdeck.mcp")
    private var listener: NWListener?
    private(set) var authToken: String
    var onToolCall: (@Sendable (String, [String: String]) async -> String)?

    init() {
        if let saved = UserDefaults.standard.string(forKey: Self.tokenDefaultsKey), !saved.isEmpty {
            self.authToken = saved
        } else {
            let fresh = Self.generateToken()
            UserDefaults.standard.set(fresh, forKey: Self.tokenDefaultsKey)
            self.authToken = fresh
        }
    }

    @discardableResult
    func regenerateToken() -> String {
        let fresh = Self.generateToken()
        UserDefaults.standard.set(fresh, forKey: Self.tokenDefaultsKey)
        authToken = fresh
        return fresh
    }

    func start() {
        guard listener == nil,
              let nwPort = NWEndpoint.Port(rawValue: Self.port) else { return }

        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        params.requiredLocalEndpoint = NWEndpoint.hostPort(host: NWEndpoint.Host("127.0.0.1"), port: nwPort)

        guard let newListener = try? NWListener(using: params) else { return }
        newListener.newConnectionHandler = { [weak self] conn in
            self?.handleConnection(conn)
        }
        newListener.start(queue: queue)
        listener = newListener
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    private func handleConnection(_ connection: NWConnection) {
        connection.start(queue: queue)
        readHTTPRequest(on: connection, accumulated: Data())
    }

    private func readHTTPRequest(on connection: NWConnection, accumulated: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 131_072) { [weak self] data, _, isComplete, error in
            guard let self else {
                connection.cancel()
                return
            }
            var buffer = accumulated
            if let data { buffer.append(data) }

            let sep = Data("\r\n\r\n".utf8)
            guard let headerEnd = buffer.range(of: sep) else {
                if isComplete || error != nil || buffer.count > 65_536 {
                    connection.cancel()
                } else {
                    self.readHTTPRequest(on: connection, accumulated: buffer)
                }
                return
            }

            let headerText = String(data: buffer[..<headerEnd.lowerBound], encoding: .utf8) ?? ""
            let lines = headerText.components(separatedBy: "\r\n")
            let requestLine = lines.first?.split(separator: " ").map(String.init) ?? []
            guard requestLine.count >= 2 else {
                self.sendHTTP(connection, status: "400 Bad Request", body: "{}")
                return
            }

            let method = requestLine[0].uppercased()
            let headers = Self.parseHeaders(lines.dropFirst())

            // Block browser-initiated CSRF / DNS-rebinding requests.
            if headers["origin"] != nil {
                self.sendHTTP(connection, status: "403 Forbidden", body: "{\"error\":\"Origin not allowed\"}")
                return
            }
            let host = headers["host"]?.lowercased() ?? ""
            let allowedHosts = ["127.0.0.1:\(Self.port)", "localhost:\(Self.port)", "127.0.0.1", "localhost"]
            guard allowedHosts.contains(host) else {
                self.sendHTTP(connection, status: "403 Forbidden", body: "{\"error\":\"Invalid host\"}")
                return
            }
            guard method == "POST" else {
                self.sendHTTP(connection, status: "405 Method Not Allowed", body: "{\"error\":\"POST required\"}")
                return
            }
            let contentType = headers["content-type"]?.lowercased() ?? ""
            guard contentType.hasPrefix("application/json") else {
                self.sendHTTP(connection, status: "415 Unsupported Media Type", body: "{\"error\":\"application/json required\"}")
                return
            }
            guard self.isAuthorized(headers["authorization"]) else {
                self.sendHTTP(connection, status: "401 Unauthorized", body: "{\"error\":\"Unauthorized\"}")
                return
            }

            let contentLength = Int(headers["content-length"] ?? "0") ?? 0
            guard contentLength >= 0, contentLength <= 1_048_576 else {
                self.sendHTTP(connection, status: "413 Payload Too Large", body: "{}")
                return
            }
            let bodyStart = headerEnd.upperBound
            let currentBodyCount = buffer.count - bodyStart
            if currentBodyCount < contentLength && !isComplete && error == nil {
                self.readHTTPRequest(on: connection, accumulated: buffer)
                return
            }

            let bodyData = buffer.subdata(in: bodyStart..<min(buffer.count, bodyStart + contentLength))
            guard let rpc = try? JSONSerialization.jsonObject(with: bodyData) as? [String: Any] else {
                self.sendHTTP(connection, status: "400 Bad Request", body: "{}")
                return
            }

            let id = rpc["id"] ?? 1
            let rpcMethod = rpc["method"] as? String ?? ""
            let params = rpc["params"] as? [String: Any] ?? [:]

            Task {
                let responseObj = await self.dispatchRPC(id: id, method: rpcMethod, params: params)
                let outData = (try? JSONSerialization.data(withJSONObject: responseObj)) ?? Data("{}".utf8)
                let outText = String(data: outData, encoding: .utf8) ?? "{}"
                self.sendHTTP(connection, status: "200 OK", body: outText)
            }
        }
    }

    private func isAuthorized(_ headerValue: String?) -> Bool {
        guard let headerValue, headerValue.hasPrefix("Bearer ") else { return false }
        let provided = String(headerValue.dropFirst("Bearer ".count)).trimmingCharacters(in: .whitespaces)
        return constantTimeEquals(provided, authToken)
    }

    private func constantTimeEquals(_ a: String, _ b: String) -> Bool {
        let aBytes = Array(a.utf8)
        let bBytes = Array(b.utf8)
        guard aBytes.count == bBytes.count else { return false }
        var diff: UInt8 = 0
        for i in aBytes.indices { diff |= aBytes[i] ^ bBytes[i] }
        return diff == 0
    }

    private static func parseHeaders(_ lines: ArraySlice<String>) -> [String: String] {
        var dict: [String: String] = [:]
        for line in lines {
            if let idx = line.firstIndex(of: ":") {
                let k = line[..<idx].trimmingCharacters(in: .whitespaces).lowercased()
                let v = line[line.index(after: idx)...].trimmingCharacters(in: .whitespaces)
                dict[k] = v
            }
        }
        return dict
    }

    private static func generateToken() -> String {
        var bytes = [UInt8](repeating: 0, count: 24)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private func dispatchRPC(id: Any, method: String, params: [String: Any]) async -> [String: Any] {
        switch method {
        case "initialize":
            return [
                "jsonrpc": "2.0",
                "id": id,
                "result": [
                    "protocolVersion": "2024-11-05",
                    "serverInfo": ["name": "galaxdeck-mcp", "version": "1.0.0"],
                    "capabilities": ["tools": [:]]
                ]
            ]
        case "tools/list":
            let tools: [[String: Any]] = [
                ["name": "get_phone_status", "description": "Get Samsung Galaxy battery, temp, latency, and connection state", "inputSchema": ["type": "object", "properties": [:]]],
                ["name": "snap_dex_screenshot", "description": "Capture live Samsung DeX window screenshot to Downloads", "inputSchema": ["type": "object", "properties": [:]]],
                ["name": "send_file_to_phone", "description": "Send a local file or APK to the Samsung Galaxy", "inputSchema": ["type": "object", "properties": ["local_path": ["type": "string"]], "required": ["local_path"]]],
                ["name": "open_url_on_phone", "description": "Open an http/https URL on the Samsung Galaxy", "inputSchema": ["type": "object", "properties": ["url": ["type": "string"]], "required": ["url"]]],
                ["name": "toggle_privacy_shield", "description": "Toggle GalaxDeck Privacy Shield on macOS", "inputSchema": ["type": "object", "properties": [:]]]
            ]
            return ["jsonrpc": "2.0", "id": id, "result": ["tools": tools]]
        case "tools/call":
            let name = params["name"] as? String ?? ""
            let rawArgs = params["arguments"] as? [String: Any] ?? [:]
            var stringArgs: [String: String] = [:]
            for (k, v) in rawArgs {
                stringArgs[k] = "\(v)"
            }
            let text = await onToolCall?(name, stringArgs) ?? "Unavailable"
            return [
                "jsonrpc": "2.0",
                "id": id,
                "result": ["content": [["type": "text", "text": text]]]
            ]
        default:
            return ["jsonrpc": "2.0", "id": id, "error": ["code": -32601, "message": "Method not found"]]
        }
    }

    private func sendHTTP(_ connection: NWConnection, status: String, body: String) {
        let bodyData = Data(body.utf8)
        let header = "HTTP/1.1 \(status)\r\nContent-Type: application/json\r\nContent-Length: \(bodyData.count)\r\nConnection: close\r\n\r\n"
        var full = Data(header.utf8)
        full.append(bodyData)
        connection.send(content: full, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }
}
