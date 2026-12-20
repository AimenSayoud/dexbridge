import Foundation

struct CommandResult: Sendable {
    let exitCode: Int32
    let output: String
}

struct BinaryCommandResult: Sendable {
    let exitCode: Int32
    let data: Data
}

enum BinaryResolver {
    static func resolve(
        name: String,
        customPath: String = "",
        extraSearchPaths: [String] = []
    ) -> String? {
        let trimmed = customPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty, FileManager.default.isExecutableFile(atPath: trimmed) {
            return trimmed
        }

        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let candidates = extraSearchPaths + [
            "/usr/local/bin/\(name)",
            "/opt/local/bin/\(name)",
            "/opt/homebrew/bin/\(name)",
            "\(home)/bin/\(name)",
            "\(home)/Applications/\(name)/\(name)",
            "\(home)/Downloads/\(name)/\(name)"
        ]

        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }
}

enum ProcessRunnerError: LocalizedError {
    case binaryNotFound(String)
    case launchFailed(String)

    var errorDescription: String? {
        switch self {
        case .binaryNotFound(let name):
            return "Could not find executable '\(name)'."
        case .launchFailed(let reason):
            return "Failed to launch process: \(reason)"
        }
    }
}

final class SupervisedProcess: @unchecked Sendable {
    private let process: Process
    private let lock = NSLock()
    private var isStopped = false

    init(process: Process) {
        self.process = process
    }

    var pid: Int32 {
        process.processIdentifier
    }

    var isRunning: Bool {
        process.isRunning
    }

    func terminate() {
        lock.lock()
        defer { lock.unlock() }
        guard !isStopped else { return }
        isStopped = true
        if process.isRunning {
            process.terminate()
        }
    }

    func terminateAndWait(graceSeconds: Double = 1.0) async {
        terminate()
        let deadline = Date().addingTimeInterval(graceSeconds)
        while process.isRunning && Date() < deadline {
            try? await Task.sleep(for: .milliseconds(50))
        }
        if process.isRunning {
            kill(process.processIdentifier, SIGKILL)
        }
    }
}

enum ProcessRunner {
    /// Env var prefixes injected by agent hosts (Orca / Antigravity / Codex). Orca uses
    /// `ORCA_PROVIDER_TREE` to find and kill every process belonging to an agent session
    /// when the session closes, so children (adb server, scrcpy) must not inherit it.
    private static let agentEnvPrefixes = ["ORCA_", "ANTIGRAVITY_", "CODEX_"]

    /// Real per-user temp dir (/var/folders/.../T/), independent of an inherited TMPDIR.
    private static let systemTempDir: String = {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
        let len = confstr(_CS_DARWIN_USER_TEMP_DIR, &buffer, buffer.count)
        if len > 0, len <= buffer.count {
            return String(decoding: buffer.prefix(len - 1).map { UInt8(bitPattern: $0) }, as: UTF8.self)
        }
        return NSTemporaryDirectory()
    }()

    private static func makeEnvironment(extra: [String: String] = [:]) -> [String: String] {
        var env = ProcessInfo.processInfo.environment

        // Detach children from any agent session DexBridge may have been launched from.
        for key in env.keys where agentEnvPrefixes.contains(where: { key.hasPrefix($0) }) {
            env.removeValue(forKey: key)
        }
        // Session-scoped temp dirs (e.g. /tmp/oacp-501/...) are deleted when the agent
        // session ends; the adb server writes its log there and fails to (re)start once
        // the directory is gone. Always use the real per-user temp dir.
        for key in ["TMPDIR", "TMP", "TEMP"] {
            env[key] = systemTempDir
        }

        let extraPaths = "/usr/local/bin:/opt/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        if let existing = env["PATH"], !existing.isEmpty {
            env["PATH"] = "\(extraPaths):\(existing)"
        } else {
            env["PATH"] = extraPaths
        }
        for (key, value) in extra {
            env[key] = value
        }
        return env
    }

    /// Drain whatever bytes are already buffered in the pipe without blocking for EOF,
    /// since daemonized child processes (e.g. `adb fork-server`) can inherit the write end.
    private static func drainNonBlocking(handle: FileHandle) -> Data {
        let fd = handle.fileDescriptor
        let flags = fcntl(fd, F_GETFL)
        if flags >= 0 {
            _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)
        }
        var drained = Data()
        var chunk = [UInt8](repeating: 0, count: 4096)
        while true {
            let count = Darwin.read(fd, &chunk, chunk.count)
            if count > 0 {
                drained.append(contentsOf: chunk[0..<count])
            } else {
                break
            }
        }
        return drained
    }

    static func runBinary(executable: String, arguments: [String]) async throws -> BinaryCommandResult {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            process.environment = makeEnvironment()

            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice

            let buffer = LockedDataBuffer()
            pipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                if !data.isEmpty {
                    buffer.append(data)
                }
            }

            process.terminationHandler = { proc in
                pipe.fileHandleForReading.readabilityHandler = nil
                let remaining = drainNonBlocking(handle: pipe.fileHandleForReading)
                if !remaining.isEmpty {
                    buffer.append(remaining)
                }
                try? pipe.fileHandleForReading.close()
                continuation.resume(returning: BinaryCommandResult(exitCode: proc.terminationStatus, data: buffer.snapshot()))
            }

            do {
                try process.run()
                try? pipe.fileHandleForWriting.close()
            } catch {
                pipe.fileHandleForReading.readabilityHandler = nil
                continuation.resume(throwing: ProcessRunnerError.launchFailed(error.localizedDescription))
            }
        }
    }

    static func run(executable: String, arguments: [String]) async throws -> CommandResult {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            process.environment = makeEnvironment()

            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe

            let buffer = LockedDataBuffer()
            pipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                if !data.isEmpty {
                    buffer.append(data)
                }
            }

            process.terminationHandler = { proc in
                pipe.fileHandleForReading.readabilityHandler = nil
                let remaining = drainNonBlocking(handle: pipe.fileHandleForReading)
                if !remaining.isEmpty {
                    buffer.append(remaining)
                }
                try? pipe.fileHandleForReading.close()
                let text = String(data: buffer.snapshot(), encoding: .utf8) ?? ""
                continuation.resume(returning: CommandResult(exitCode: proc.terminationStatus, output: text))
            }

            do {
                try process.run()
                try? pipe.fileHandleForWriting.close()
            } catch {
                pipe.fileHandleForReading.readabilityHandler = nil
                continuation.resume(throwing: ProcessRunnerError.launchFailed(error.localizedDescription))
            }
        }
    }

    static func startStreaming(
        executable: String,
        arguments: [String],
        extraEnvironment: [String: String] = [:],
        onLine: @escaping @Sendable (String) -> Void,
        onExit: @escaping @Sendable (Int32) -> Void
    ) throws -> SupervisedProcess {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = makeEnvironment(extra: extraEnvironment)

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        let lineBuffer = LockedLineBuffer()

        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            for line in lineBuffer.push(data) {
                onLine(line)
            }
        }

        process.terminationHandler = { proc in
            pipe.fileHandleForReading.readabilityHandler = nil
            let remaining = drainNonBlocking(handle: pipe.fileHandleForReading)
            if !remaining.isEmpty {
                for line in lineBuffer.push(remaining) {
                    onLine(line)
                }
            }
            if let tail = lineBuffer.flushRemainder() {
                onLine(tail)
            }
            try? pipe.fileHandleForReading.close()
            onExit(proc.terminationStatus)
        }

        do {
            try process.run()
            try? pipe.fileHandleForWriting.close()
        } catch {
            pipe.fileHandleForReading.readabilityHandler = nil
            throw ProcessRunnerError.launchFailed(error.localizedDescription)
        }

        return SupervisedProcess(process: process)
    }
}

private final class LockedDataBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()

    func append(_ chunk: Data) {
        lock.lock()
        data.append(chunk)
        lock.unlock()
    }

    func snapshot() -> Data {
        lock.lock()
        defer { lock.unlock() }
        return data
    }
}

private final class LockedLineBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer = Data()

    func push(_ chunk: Data) -> [String] {
        lock.lock()
        defer { lock.unlock() }
        buffer.append(chunk)
        var lines: [String] = []
        while let range = buffer.firstRange(of: Data([0x0A])) {
            let lineData = buffer.subdata(in: 0..<range.lowerBound)
            buffer.removeSubrange(0...range.lowerBound)
            if let line = String(data: lineData, encoding: .utf8)?
                .trimmingCharacters(in: .carriageReturnsAndNewlines),
               !line.isEmpty {
                lines.append(line)
            }
        }
        return lines
    }

    func flushRemainder() -> String? {
        lock.lock()
        defer { lock.unlock() }
        guard !buffer.isEmpty else { return nil }
        let line = String(data: buffer, encoding: .utf8)?
            .trimmingCharacters(in: .carriageReturnsAndNewlines)
        buffer.removeAll()
        return (line?.isEmpty == false) ? line : nil
    }
}

private extension CharacterSet {
    static let carriageReturnsAndNewlines = CharacterSet(charactersIn: "\r\n")
}
