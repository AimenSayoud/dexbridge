import AVFoundation
import CoreGraphics
import Foundation
import ScreenCaptureKit

enum SystemAudioCaptureError: LocalizedError {
    case noDisplay
    case permissionDenied(String)

    var errorDescription: String? {
        switch self {
        case .noDisplay:
            return "No display available to capture Mac system audio."
        case .permissionDenied(let detail):
            return "Screen & System Audio Recording permission required. \(detail)"
        }
    }
}

/// Captures Mac system audio directly via ScreenCaptureKit (no BlackHole required)
/// and emits fixed 10 ms (480 frames, 48 kHz, 16-bit stereo) PCM blocks.
final class SystemAudioCapture: NSObject, AudioSource, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    let format = AudioStreamFormat(sampleRate: 48000, channels: 2, blockFrames: 480, content: "system")
    var onBlock: (@Sendable (Data) -> Void)?
    var onLevel: (@Sendable (Float) -> Void)?
    var onFailure: (@Sendable (Error) -> Void)?

    private let queue = DispatchQueue(label: "com.aymen.galaxdeck.system-audio")
    private var stream: SCStream?
    private var accumulator = Data()
    private var starting = false

    static var isAuthorized: Bool { CGPreflightScreenCaptureAccess() }

    func start() throws {
        guard stream == nil, !starting else { return }

        if !CGPreflightScreenCaptureAccess() {
            if !CGRequestScreenCaptureAccess() {
                throw SystemAudioCaptureError.permissionDenied(
                    "Enable GalaxDeck in System Settings › Privacy & Security › Screen & System Audio Recording."
                )
            }
        }

        starting = true
        accumulator.removeAll(keepingCapacity: true)

        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.beginCapture()
            } catch {
                self.starting = false
                self.onFailure?(Self.describe(error))
            }
        }
    }

    private func beginCapture() async throws {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        guard let display = content.displays.first else { throw SystemAudioCaptureError.noDisplay }

        let configuration = SCStreamConfiguration()
        configuration.capturesAudio = true
        configuration.sampleRate = format.sampleRate
        configuration.channelCount = format.channels
        configuration.excludesCurrentProcessAudio = true
        configuration.width = 2
        configuration.height = 2
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 2)
        configuration.showsCursor = false

        let filter = SCContentFilter(display: display, excludingApplications: [], exceptingWindows: [])
        let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
        try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
        try await stream.startCapture()

        self.stream = stream
        self.starting = false
    }

    private static func describe(_ error: Error) -> Error {
        let text = error.localizedDescription
        if text.localizedCaseInsensitiveContains("declined")
            || text.localizedCaseInsensitiveContains("permission")
            || (error as NSError).domain == "com.apple.ScreenCaptureKit.SCStreamErrorDomain" {
            return SystemAudioCaptureError.permissionDenied(
                "Enable GalaxDeck in System Settings › Privacy & Security › Screen & System Audio Recording (toggle off/on after rebuilds)."
            )
        }
        return error
    }

    func stop() {
        starting = false
        guard let stream else { return }
        self.stream = nil
        Task { try? await stream.stopCapture() }
        queue.async { [weak self] in
            self?.accumulator.removeAll(keepingCapacity: false)
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        self.stream = nil
        onFailure?(Self.describe(error))
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of outputType: SCStreamOutputType) {
        guard outputType == .audio, sampleBuffer.isValid else { return }
        try? sampleBuffer.withAudioBufferList { list, _ in
            consume(list)
        }
    }

    private func consume(_ list: UnsafeMutableAudioBufferListPointer) {
        guard let firstBuffer = list.first,
              let firstData = firstBuffer.mData else { return }

        let frames = Int(firstBuffer.mDataByteSize) / MemoryLayout<Float32>.size
        guard frames > 0 else { return }

        let wanted = format.channels
        let planes: [UnsafePointer<Float32>] = (0..<wanted).map { channel in
            let source = channel < list.count ? channel : 0
            let data = list[source].mData ?? firstData
            return UnsafePointer(data.assumingMemoryBound(to: Float32.self))
        }

        var peak: Float = 0
        var pcm = Data(count: frames * wanted * 2)
        pcm.withUnsafeMutableBytes { raw in
            let out = raw.bindMemory(to: Int16.self)
            for frame in 0..<frames {
                for channel in 0..<wanted {
                    let sample = planes[channel][frame]
                    let mag = abs(sample)
                    if mag > peak { peak = mag }
                    out[frame * wanted + channel] = Int16(max(-1.0, min(1.0, sample)) * 32767.0)
                }
            }
        }

        accumulator.append(pcm)
        let blockBytes = format.blockBytes
        while accumulator.count >= blockBytes {
            let block = Data(accumulator.prefix(blockBytes))
            accumulator.removeFirst(blockBytes)
            onBlock?(block)
        }
        onLevel?(min(peak, 1.0))
    }
}
