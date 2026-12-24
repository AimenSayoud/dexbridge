import AVFoundation
import CoreAudio
import Foundation

enum AudioCaptureError: LocalizedError {
    case noAudioUnit
    case deviceRejected(OSStatus)
    case unusableFormat(String)
    case missingBlackHole

    var errorDescription: String? {
        switch self {
        case .noAudioUnit: return "The input node has no audio unit."
        case .deviceRejected(let status): return "Core Audio refused the device (status \(status))."
        case .unusableFormat(let detail): return "Unusable capture format: \(detail)."
        case .missingBlackHole: return "BlackHole 2ch is not installed. Run: brew install blackhole-2ch"
        }
    }
}

/// Captures from a specific Core Audio input device (primary: BlackHole 2ch, or Mac microphone).
/// Emits steady fixed-size interleaved 16-bit LE PCM blocks.
final class DeviceCapture: AudioSource, @unchecked Sendable {
    private(set) var format: AudioStreamFormat
    var onBlock: (@Sendable (Data) -> Void)?
    var onLevel: (@Sendable (Float) -> Void)?
    var onFailure: (@Sendable (Error) -> Void)?

    var gain: Float = 1.0

    private let engine = AVAudioEngine()
    private let deviceID: AudioDeviceID
    private let mono: Bool
    private var accumulator = Data()
    private var running = false

    init(deviceID: AudioDeviceID, blockFrames: Int = 480, mono: Bool = false, content: String = "loopback") {
        self.deviceID = deviceID
        self.mono = mono
        self.format = AudioStreamFormat(
            sampleRate: AudioDevices.nominalRate(deviceID),
            channels: mono ? 1 : 2,
            blockFrames: blockFrames,
            content: content
        )
    }

    func start() throws {
        guard !running else { return }

        guard let unit = engine.inputNode.audioUnit else { throw AudioCaptureError.noAudioUnit }
        var id = deviceID
        let status = AudioUnitSetProperty(
            unit,
            kAudioOutputUnitProperty_CurrentDevice,
            kAudioUnitScope_Global,
            0,
            &id,
            UInt32(MemoryLayout<AudioDeviceID>.size)
        )
        guard status == noErr else { throw AudioCaptureError.deviceRejected(status) }

        let hardware = engine.inputNode.outputFormat(forBus: 0)
        guard hardware.channelCount > 0, hardware.sampleRate > 0 else {
            throw AudioCaptureError.unusableFormat("\(hardware.channelCount)ch @ \(hardware.sampleRate)Hz")
        }

        let channels = mono ? 1 : min(2, Int(hardware.channelCount))
        format = AudioStreamFormat(
            sampleRate: Int(hardware.sampleRate.rounded()),
            channels: channels,
            blockFrames: format.blockFrames,
            content: format.content
        )
        accumulator.removeAll(keepingCapacity: true)

        engine.inputNode.installTap(onBus: 0, bufferSize: 1024, format: hardware) { [weak self] buffer, _ in
            self?.consume(buffer)
        }
        engine.prepare()
        try engine.start()
        running = true
    }

    func stop() {
        guard running else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        running = false
        accumulator.removeAll(keepingCapacity: false)
    }

    private func consume(_ buffer: AVAudioPCMBuffer) {
        guard let channelData = buffer.floatChannelData else { return }
        let frames = Int(buffer.frameLength)
        guard frames > 0 else { return }

        let sourceChannels = Int(buffer.format.channelCount)
        let wanted = format.channels
        let currentGain = gain
        var peak: Float = 0

        var pcm = Data(count: frames * wanted * 2)
        pcm.withUnsafeMutableBytes { raw in
            let out = raw.bindMemory(to: Int16.self)
            for frame in 0..<frames {
                if mono {
                    var sum: Float = 0
                    for ch in 0..<sourceChannels { sum += channelData[ch][frame] }
                    let sample = sum / Float(max(1, sourceChannels)) * currentGain
                    let mag = abs(sample)
                    if mag > peak { peak = mag }
                    out[frame] = Int16(max(-1.0, min(1.0, sample)) * 32767.0)
                    continue
                }
                for ch in 0..<wanted {
                    let src = ch < sourceChannels ? ch : 0
                    let sample = channelData[src][frame] * currentGain
                    let mag = abs(sample)
                    if mag > peak { peak = mag }
                    out[frame * wanted + ch] = Int16(max(-1.0, min(1.0, sample)) * 32767.0)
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
