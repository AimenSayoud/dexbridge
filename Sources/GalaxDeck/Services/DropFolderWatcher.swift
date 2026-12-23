import Darwin
import Foundation

/// Zero-polling filesystem watcher on `~/GalaxDeck Drop` using kqueue (`DispatchSource`).
/// Newly dropped files are emitted once via `onNewFile`.
final class DropFolderWatcher: @unchecked Sendable {
    static let folderURL: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("GalaxDeck Drop", isDirectory: true)

    private let queue = DispatchQueue(label: "com.aymen.galaxdeck.drop-folder")
    private var fd: Int32 = -1
    private var source: DispatchSourceFileSystemObject?
    private var knownFiles: Set<String> = []

    var onNewFile: (@Sendable (URL) -> Void)?

    func start() {
        stop()
        let url = Self.folderURL
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)

        let existing = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
        knownFiles = Set(existing)

        let descriptor = open(url.path, O_EVTONLY)
        guard descriptor >= 0 else { return }
        fd = descriptor

        let src = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor,
            eventMask: [.write, .rename, .extend],
            queue: queue
        )
        src.setEventHandler { [weak self] in
            self?.scan()
        }
        src.setCancelHandler { [descriptor] in
            close(descriptor)
        }
        source = src
        src.resume()
    }

    func stop() {
        if let src = source {
            source = nil
            src.cancel()
        }
        fd = -1
        knownFiles.removeAll()
    }

    private func scan() {
        let url = Self.folderURL
        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: url.path) else { return }
        let current = Set(entries)
        let added = current.subtracting(knownFiles)
        knownFiles = current

        for name in added where !name.hasPrefix(".") && !name.hasSuffix(".crdownload") && !name.hasSuffix(".part") {
            let fileURL = url.appendingPathComponent(name)
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: fileURL.path, isDirectory: &isDir) else { continue }
            onNewFile?(fileURL)
        }
    }
}
