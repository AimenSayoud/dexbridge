import Foundation

struct ScrcpyService: Sendable {
    func scrcpyPath(customPath: String) -> String? {
        BinaryResolver.resolve(name: "scrcpy", customPath: customPath)
    }

    func launch(
        scrcpyBinary: String,
        arguments: [String],
        adbBinary: String? = nil,
        onLine: @escaping @Sendable (String) -> Void,
        onExit: @escaping @Sendable (Int32) -> Void
    ) throws -> SupervisedProcess {
        var env: [String: String] = [:]
        if let adbBinary, !adbBinary.isEmpty {
            env["ADB"] = adbBinary
        }
        return try ProcessRunner.startStreaming(
            executable: scrcpyBinary,
            arguments: arguments,
            extraEnvironment: env,
            onLine: onLine,
            onExit: onExit
        )
    }
}
