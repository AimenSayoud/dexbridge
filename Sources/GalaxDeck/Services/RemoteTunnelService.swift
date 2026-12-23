import Foundation

/// Optional zero-VPN outbound TLS tunnel via `cloudflared` (`trycloudflare.com`).
/// Exposes Companion WebSocket (:47892) over a single WSS endpoint for strict dorm Wi-Fi / 5G.
final class RemoteTunnelService: @unchecked Sendable {
    private let lock = NSLock()
    private var process: SupervisedProcess?
    private(set) var publicWSSURL: String?

    var isRunning: Bool {
        lock.lock()
        defer { lock.unlock() }
        return process?.isRunning == true
    }

    func start(
        localPort: UInt16 = CompanionServerService.port,
        onURL: @escaping @Sendable (String) -> Void,
        onStopped: @escaping @Sendable (String) -> Void
    ) -> Bool {
        guard let cloudflared = BinaryResolver.resolve(name: "cloudflared") else {
            onStopped("Install cloudflared first: brew install cloudflared")
            return false
        }
        stop()

        do {
            let proc = try ProcessRunner.startStreaming(
                executable: cloudflared,
                arguments: ["tunnel", "--url", "http://127.0.0.1:\(localPort)", "--no-autoupdate"],
                onLine: { [weak self] line in
                    guard let self else { return }
                    guard let range = line.range(of: #"https://[a-zA-Z0-9-]+\.trycloudflare\.com"#, options: .regularExpression) else {
                        return
                    }
                    let httpsURL = String(line[range])
                    let wssURL = httpsURL.replacingOccurrences(of: "https://", with: "wss://")
                    self.lock.lock()
                    let changed = self.publicWSSURL != wssURL
                    self.publicWSSURL = wssURL
                    self.lock.unlock()
                    if changed {
                        onURL(wssURL)
                    }
                },
                onExit: { [weak self] code in
                    self?.lock.lock()
                    self?.process = nil
                    self?.publicWSSURL = nil
                    self?.lock.unlock()
                    onStopped("Remote tunnel stopped (code \(code))")
                }
            )
            lock.lock()
            process = proc
            lock.unlock()
            return true
        } catch {
            onStopped("Failed to start cloudflared: \(error.localizedDescription)")
            return false
        }
    }

    func stop() {
        lock.lock()
        let proc = process
        process = nil
        publicWSSURL = nil
        lock.unlock()
        proc?.terminate()
    }
}
