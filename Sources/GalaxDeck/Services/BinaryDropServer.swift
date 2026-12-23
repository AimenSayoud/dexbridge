import Foundation
import Network

final class BinaryDropServer: @unchecked Sendable {
    static let port: UInt16 = 47893

    private let queue = DispatchQueue(label: "com.aymen.galaxdeck.binary-drop")
    private var listener: NWListener?
    private let tokenProvider: @Sendable () -> String
    var onFileReceived: (@Sendable (URL) -> Void)?
    var onError: (@Sendable (String) -> Void)?
    /// Called when the phone finished pulling an offered file (offerId, success).
    var onOfferCompleted: (@Sendable (String, Bool) -> Void)?

    // MARK: Mac -> phone offers (no ADB): the Mac announces a file over the companion
    // WebSocket, and the phone pulls it from this server with the pairing token.
    private struct Offer {
        let url: URL
        let expires: Date
        let deleteAfter: Bool
    }
    private let offersLock = NSLock()
    private var offers: [String: Offer] = [:]

    /// Registers a file the phone may download once within `ttl`. Returns the offer id.
    func registerOffer(url: URL, deleteAfterTransfer: Bool = false, ttl: TimeInterval = 600) -> String {
        let id = UUID().uuidString
        offersLock.lock()
        let now = Date()
        offers = offers.filter { $0.value.expires > now }
        offers[id] = Offer(url: url, expires: now.addingTimeInterval(ttl), deleteAfter: deleteAfterTransfer)
        offersLock.unlock()
        return id
    }

    private func takeOffer(_ id: String) -> Offer? {
        offersLock.lock()
        defer { offersLock.unlock() }
        guard let offer = offers.removeValue(forKey: id), offer.expires > Date() else { return nil }
        return offer
    }

    init(tokenProvider: @escaping @Sendable () -> String) {
        self.tokenProvider = tokenProvider
    }

    func start() {
        guard listener == nil,
              let nwPort = NWEndpoint.Port(rawValue: Self.port),
              let newListener = try? NWListener(using: .tcp, on: nwPort) else {
            return
        }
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
        readExact(bytes: 8, on: connection) { [weak self] lengthData in
            guard let self, let lengthData, lengthData.count == 8 else {
                connection.cancel()
                return
            }
            let headerLen = lengthData.withUnsafeBytes { ptr -> UInt64 in
                UInt64(bigEndian: ptr.load(as: UInt64.self))
            }
            guard headerLen > 0, headerLen <= 16_384 else {
                connection.cancel()
                return
            }

            self.readExact(bytes: Int(headerLen), on: connection) { [weak self] headerData in
                guard let self,
                      let headerData,
                      let obj = try? JSONSerialization.jsonObject(with: headerData) as? [String: Any],
                      let token = obj["token"] as? String,
                      self.constantTimeEquals(token, self.tokenProvider()) else {
                    self?.onError?("Rejected unauthorized binary drop")
                    connection.cancel()
                    return
                }

                if (obj["op"] as? String) == "pull" {
                    self.servePull(offerId: obj["offerId"] as? String ?? "", on: connection)
                    return
                }

                guard let rawName = obj["fileName"] as? String else {
                    self.onError?("Missing fileName in binary drop")
                    connection.cancel()
                    return
                }

                let safeName = URL(fileURLWithPath: rawName).lastPathComponent
                let destURL = self.uniqueDownloadsURL(fileName: safeName.isEmpty ? "GalaxDeck-File" : safeName)
                FileManager.default.createFile(atPath: destURL.path, contents: nil)
                guard let handle = try? FileHandle(forWritingTo: destURL) else {
                    connection.cancel()
                    return
                }

                self.streamBody(on: connection, to: handle, destURL: destURL)
            }
        }
    }

    /// Pull response: 8-byte big-endian size, then raw bytes, then close.
    private func servePull(offerId: String, on connection: NWConnection) {
        guard let offer = takeOffer(offerId),
              let handle = try? FileHandle(forReadingFrom: offer.url),
              let attrs = try? FileManager.default.attributesOfItem(atPath: offer.url.path),
              let size = (attrs[.size] as? NSNumber)?.uint64Value else {
            onError?("Phone requested unknown or expired file offer")
            var notFound = UInt64.max.bigEndian
            connection.send(content: Data(bytes: &notFound, count: 8), completion: .contentProcessed { _ in
                connection.cancel()
            })
            return
        }
        var sizeBE = size.bigEndian
        let header = Data(bytes: &sizeBE, count: 8)
        connection.send(content: header, completion: .contentProcessed { [weak self] error in
            guard error == nil else {
                try? handle.close()
                connection.cancel()
                self?.finishOffer(offerId, offer: offer, success: false)
                return
            }
            self?.sendChunks(from: handle, on: connection, offerId: offerId, offer: offer)
        })
    }

    private func sendChunks(from handle: FileHandle, on connection: NWConnection, offerId: String, offer: Offer) {
        let chunk = (try? handle.read(upToCount: 262_144)) ?? Data()
        if chunk.isEmpty {
            try? handle.close()
            connection.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { [weak self] _ in
                connection.cancel()
                self?.finishOffer(offerId, offer: offer, success: true)
            })
            return
        }
        connection.send(content: chunk, completion: .contentProcessed { [weak self] error in
            if error != nil {
                try? handle.close()
                connection.cancel()
                self?.finishOffer(offerId, offer: offer, success: false)
            } else {
                self?.sendChunks(from: handle, on: connection, offerId: offerId, offer: offer)
            }
        })
    }

    private func finishOffer(_ id: String, offer: Offer, success: Bool) {
        if offer.deleteAfter {
            try? FileManager.default.removeItem(at: offer.url)
        }
        onOfferCompleted?(id, success)
    }

    private func streamBody(on connection: NWConnection, to handle: FileHandle, destURL: URL) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            if let data, !data.isEmpty {
                try? handle.write(contentsOf: data)
            }
            if isComplete || error != nil {
                try? handle.close()
                connection.cancel()
                if error == nil {
                    self?.onFileReceived?(destURL)
                }
            } else {
                self?.streamBody(on: connection, to: handle, destURL: destURL)
            }
        }
    }

    private func readExact(bytes: Int, on connection: NWConnection, completion: @escaping @Sendable (Data?) -> Void) {
        connection.receive(minimumIncompleteLength: bytes, maximumLength: bytes) { data, _, _, _ in
            completion(data)
        }
    }

    private func uniqueDownloadsURL(fileName: String) -> URL {
        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
        var candidate = downloads.appendingPathComponent(fileName)
        let base = candidate.deletingPathExtension().lastPathComponent
        let ext = candidate.pathExtension
        var index = 1
        while FileManager.default.fileExists(atPath: candidate.path) {
            let nextName = ext.isEmpty ? "\(base)-\(index)" : "\(base)-\(index).\(ext)"
            candidate = downloads.appendingPathComponent(nextName)
            index += 1
        }
        return candidate
    }

    private func constantTimeEquals(_ a: String, _ b: String) -> Bool {
        let aBytes = Array(a.utf8)
        let bBytes = Array(b.utf8)
        guard aBytes.count == bBytes.count else { return false }
        var diff: UInt8 = 0
        for i in aBytes.indices { diff |= aBytes[i] ^ bBytes[i] }
        return diff == 0
    }
}
