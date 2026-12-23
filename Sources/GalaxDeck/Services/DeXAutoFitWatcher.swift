import Foundation

/// Zero-polling event listener watching `ActivityTaskManager:I` logcat lines strictly for
/// `Displayed <package>/...` events while DeX is active. Calls `onAppDisplayed(package)` once
/// per newly displayed app so oversized windows can be auto-fitted above the DeX taskbar.
final class DeXAutoFitWatcher: @unchecked Sendable {
    private let lock = NSLock()
    private var process: SupervisedProcess?
    private var lastTriggerTime: TimeInterval = 0
    var onAppDisplayed: (@Sendable (String) -> Void)?

    func start(adbBinary: String, serial: String) {
        stop()
        do {
            let proc = try ProcessRunner.startStreaming(
                executable: adbBinary,
                arguments: ["-s", serial, "logcat", "-T", "1", "-v", "brief", "-s", "ActivityTaskManager:I"],
                onLine: { [weak self] line in
                    guard let self, line.contains("Displayed ") else { return }
                    guard let pkg = Self.extractPackage(from: line),
                          pkg != "com.sec.android.app.launcher" else { return }
                    let now = ProcessInfo.processInfo.systemUptime
                    self.lock.lock()
                    let elapsed = now - self.lastTriggerTime
                    guard elapsed >= 0.6 else {
                        self.lock.unlock()
                        return
                    }
                    self.lastTriggerTime = now
                    self.lock.unlock()
                    self.onAppDisplayed?(pkg)
                },
                onExit: { [weak self] _ in
                    self?.lock.lock()
                    self?.process = nil
                    self?.lock.unlock()
                }
            )
            lock.lock()
            process = proc
            lock.unlock()
        } catch {
            // Silently ignore if logcat cannot start
        }
    }

    func stop() {
        lock.lock()
        let proc = process
        process = nil
        lock.unlock()
        proc?.terminate()
    }

    private static func extractPackage(from line: String) -> String? {
        guard let range = line.range(of: "Displayed ") else { return nil }
        let rest = line[range.upperBound...]
        let pkg = rest.prefix(while: { $0 != "/" && $0 != " " })
        return pkg.isEmpty ? nil : String(pkg)
    }
}
