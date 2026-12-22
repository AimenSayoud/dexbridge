import Foundation
import Network
import Security

final class WebDAVServerService: @unchecked Sendable {
    static let port: UInt16 = 47895
    static let username = "galaxdeck"
    private static let passwordDefaultsKey = "GalaxDeck.WebDAVPassword.v1"

    private let queue = DispatchQueue(label: "com.aymen.galaxdeck.webdav")
    private var listener: NWListener?
    private let adbService = ADBService()
    private let contextProvider: @Sendable () async -> (adb: String?, serial: String?)
    let password: String

    init(contextProvider: @escaping @Sendable () async -> (adb: String?, serial: String?)) {
        self.contextProvider = contextProvider
        if let saved = UserDefaults.standard.string(forKey: Self.passwordDefaultsKey), !saved.isEmpty {
            self.password = saved
        } else {
            let fresh = Self.generatePassword()
            UserDefaults.standard.set(fresh, forKey: Self.passwordDefaultsKey)
            self.password = fresh
        }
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
                if isComplete || error != nil {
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
                connection.cancel()
                return
            }

            let method = requestLine[0].uppercased()
            let rawPath = requestLine[1]
            let headers = Self.parseHeaders(lines.dropFirst())

            if headers["origin"] != nil {
                self.sendResponse(connection, status: "403 Forbidden", headers: [:], body: Data())
                return
            }
            let host = headers["host"]?.lowercased() ?? ""
            let allowedHosts = ["127.0.0.1:\(Self.port)", "localhost:\(Self.port)", "127.0.0.1", "localhost"]
            guard allowedHosts.contains(host) else {
                self.sendResponse(connection, status: "403 Forbidden", headers: [:], body: Data())
                return
            }
            guard self.isAuthorized(headers["authorization"]) else {
                self.sendResponse(
                    connection,
                    status: "401 Unauthorized",
                    headers: ["WWW-Authenticate": "Basic realm=\"GalaxDeck\""],
                    body: Data("Unauthorized".utf8)
                )
                return
            }

            let contentLength = Int(headers["content-length"] ?? "0") ?? 0
            let bodyStart = headerEnd.upperBound
            let currentBodyCount = buffer.count - bodyStart

            if currentBodyCount < contentLength && !isComplete && error == nil {
                self.readHTTPRequest(on: connection, accumulated: buffer)
                return
            }

            let bodyData = buffer.subdata(in: bodyStart..<min(buffer.count, bodyStart + contentLength))
            Task {
                await self.dispatchWebDAV(method: method, rawPath: rawPath, headers: headers, body: bodyData, connection: connection)
            }
        }
    }

    private func dispatchWebDAV(
        method: String,
        rawPath: String,
        headers: [String: String],
        body: Data,
        connection: NWConnection
    ) async {
        guard let resolved = Self.resolveSafeAndroidPath(from: rawPath) else {
            sendResponse(connection, status: "403 Forbidden", headers: [:], body: Data("Invalid path".utf8))
            return
        }
        let decodedPath = resolved.decodedPath
        let androidPath = resolved.androidPath

        if method == "OPTIONS" {
            sendResponse(
                connection,
                status: "200 OK",
                headers: [
                    "DAV": "1, 2",
                    "Allow": "OPTIONS, PROPFIND, GET, HEAD, PUT, MKCOL, DELETE, MOVE",
                    "MS-Author-Via": "DAV"
                ],
                body: Data()
            )
            return
        }

        let ctx = await contextProvider()
        guard let adb = ctx.adb, let serial = ctx.serial else {
            sendResponse(connection, status: "503 Service Unavailable", headers: [:], body: Data("Phone not connected".utf8))
            return
        }

        switch method {
        case "PROPFIND":
            let depth = headers["depth"] ?? "1"
            let xml = await buildPropfindXML(adb: adb, serial: serial, androidPath: androidPath, requestPath: decodedPath, depth: depth)
            sendResponse(
                connection,
                status: "207 Multi-Status",
                headers: ["Content-Type": "application/xml; charset=utf-8"],
                body: Data(xml.utf8)
            )

        case "GET", "HEAD":
            let tmpDir = FileManager.default.temporaryDirectory
            if let local = try? await adbService.pullFile(adbBinary: adb, serial: serial, remotePath: androidPath, destinationDir: tmpDir),
               let fileData = try? Data(contentsOf: local) {
                try? FileManager.default.removeItem(at: local)
                sendResponse(
                    connection,
                    status: "200 OK",
                    headers: [
                        "Content-Type": "application/octet-stream",
                        "Content-Length": "\(fileData.count)"
                    ],
                    body: method == "HEAD" ? Data() : fileData
                )
            } else {
                sendResponse(connection, status: "404 Not Found", headers: [:], body: Data())
            }

        case "PUT":
            let name = URL(fileURLWithPath: androidPath).lastPathComponent
            let parentDir = URL(fileURLWithPath: androidPath).deletingLastPathComponent().path
            let tmpURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString)-\(name)")
            try? body.write(to: tmpURL)
            let res = try? await adbService.pushFile(adbBinary: adb, serial: serial, localURL: tmpURL, remoteDir: parentDir)
            try? FileManager.default.removeItem(at: tmpURL)
            sendResponse(connection, status: (res?.exitCode == 0) ? "201 Created" : "500 Internal Server Error", headers: [:], body: Data())

        case "MKCOL":
            let res = try? await adbService.createRemoteDirectory(adbBinary: adb, serial: serial, path: androidPath)
            sendResponse(connection, status: (res?.exitCode == 0) ? "201 Created" : "500 Internal Server Error", headers: [:], body: Data())

        case "DELETE":
            guard !Self.isProtectedRootOrTopLevel(androidPath) else {
                sendResponse(connection, status: "403 Forbidden", headers: [:], body: Data("Refusing to delete root or top-level folder".utf8))
                return
            }
            let res = try? await adbService.deleteRemoteFile(adbBinary: adb, serial: serial, remotePath: androidPath)
            sendResponse(connection, status: (res?.exitCode == 0) ? "204 No Content" : "500 Internal Server Error", headers: [:], body: Data())

        case "MOVE":
            if !Self.isProtectedRootOrTopLevel(androidPath),
               let destHeader = headers["destination"],
               let destURL = URL(string: destHeader),
               let destResolved = Self.resolveSafeAndroidPath(from: destURL.path),
               destResolved.androidPath != "/sdcard" {
                let res = try? await adbService.renameRemoteItem(adbBinary: adb, serial: serial, oldPath: androidPath, newPath: destResolved.androidPath)
                sendResponse(connection, status: (res?.exitCode == 0) ? "201 Created" : "500 Internal Server Error", headers: [:], body: Data())
            } else {
                sendResponse(connection, status: "400 Bad Request", headers: [:], body: Data())
            }

        default:
            sendResponse(connection, status: "405 Method Not Allowed", headers: [:], body: Data())
        }
    }

    private func buildPropfindXML(adb: String, serial: String, androidPath: String, requestPath: String, depth: String) async -> String {
        var entries: [(href: String, isDir: Bool, size: Int64)] = []
        let cleanHref = requestPath.hasSuffix("/") ? requestPath : "\(requestPath)/"
        entries.append((cleanHref, true, 0))

        if depth != "0",
           let items = try? await adbService.listRemoteDirectory(adbBinary: adb, serial: serial, path: androidPath) {
            for item in items {
                let encoded = item.name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? item.name
                let href = "\(cleanHref)\(encoded)" + (item.isDirectory ? "/" : "")
                entries.append((href, item.isDirectory, item.sizeBytes ?? 0))
            }
        }

        var xml = "<?xml version=\"1.0\" encoding=\"utf-8\"?>\n<D:multistatus xmlns:D=\"DAV:\">\n"
        for e in entries {
            xml += """
              <D:response>
                <D:href>\(e.href)</D:href>
                <D:propstat>
                  <D:prop>
                    <D:resourcetype>\(e.isDir ? "<D:collection/>" : "")</D:resourcetype>
                    \(e.isDir ? "" : "<D:getcontentlength>\(e.size)</D:getcontentlength>")
                  </D:prop>
                  <D:status>HTTP/1.1 200 OK</D:status>
                </D:propstat>
              </D:response>\n
            """
        }
        xml += "</D:multistatus>"
        return xml
    }

    private func sendResponse(_ connection: NWConnection, status: String, headers: [String: String], body: Data) {
        var headerText = "HTTP/1.1 \(status)\r\n"
        for (k, v) in headers {
            headerText += "\(k): \(v)\r\n"
        }
        if headers["Content-Length"] == nil {
            headerText += "Content-Length: \(body.count)\r\n"
        }
        headerText += "Connection: close\r\n\r\n"
        var full = Data(headerText.utf8)
        full.append(body)
        connection.send(content: full, completion: .contentProcessed { _ in
            connection.cancel()
        })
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

    private func isAuthorized(_ headerValue: String?) -> Bool {
        guard let headerValue, headerValue.hasPrefix("Basic "),
              let decoded = Data(base64Encoded: String(headerValue.dropFirst("Basic ".count))),
              let creds = String(data: decoded, encoding: .utf8),
              let colon = creds.firstIndex(of: ":") else {
            return false
        }
        let user = String(creds[..<colon])
        let pass = String(creds[creds.index(after: colon)...])
        return user == Self.username && constantTimeEquals(pass, password)
    }

    private func constantTimeEquals(_ a: String, _ b: String) -> Bool {
        let aBytes = Array(a.utf8)
        let bBytes = Array(b.utf8)
        guard aBytes.count == bBytes.count else { return false }
        var diff: UInt8 = 0
        for i in aBytes.indices { diff |= aBytes[i] ^ bBytes[i] }
        return diff == 0
    }

    private static func resolveSafeAndroidPath(from rawPath: String) -> (decodedPath: String, androidPath: String)? {
        let pathOnly = rawPath.split(separator: "?", maxSplits: 1).first.map(String.init) ?? rawPath
        guard let decoded = pathOnly.removingPercentEncoding else { return nil }
        guard !decoded.contains("\0"), !decoded.contains("\\") else { return nil }
        let segments = decoded.split(separator: "/").map(String.init)
        for seg in segments where seg == "." || seg == ".." {
            return nil
        }
        if segments.isEmpty {
            return ("/", "/sdcard")
        }
        let joined = segments.joined(separator: "/")
        return ("/\(joined)", "/sdcard/\(joined)")
    }

    private static func isProtectedRootOrTopLevel(_ androidPath: String) -> Bool {
        if androidPath == "/sdcard" { return true }
        let protectedTop: Set<String> = [
            "/sdcard/Android", "/sdcard/DCIM", "/sdcard/Documents",
            "/sdcard/Download", "/sdcard/Movies", "/sdcard/Music",
            "/sdcard/Pictures", "/sdcard/Alarms", "/sdcard/Notifications",
            "/sdcard/Ringtones"
        ]
        return protectedTop.contains(androidPath)
    }

    private static func generatePassword() -> String {
        var bytes = [UInt8](repeating: 0, count: 18)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
