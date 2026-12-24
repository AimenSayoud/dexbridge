import AVFoundation
import CoreAudio
import Foundation

/// Plays captured BlackHole audio locally out of Mac speakers so routing output
/// to BlackHole 2ch does not silence the Mac.
final class MonitorPlayback: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private var source: AVAudioSourceNode?
    private let format: AudioStreamFormat
    private var running = false

    private let ring: UnsafeMutablePointer<Float>
    private let capacity: Int
    private var writeIndex = 0
    private var readIndex = 0
    private var lock = os_unfair_lock_s()

    var volume: Float = 1.0 {
        didSet { engine.mainMixerNode.outputVolume = max(0, min(1, volume)) }
    }

    init(format: AudioStreamFormat) {
        self.format = format
        self.capacity = max(1, format.sampleRate * format.channels / 4)
        self.ring = .allocate(capacity: capacity)
        self.ring.initialize(repeating: 0, count: capacity)
    }

    deinit {
        stop()
        ring.deallocate()
    }

    func start(deviceID: AudioDeviceID?) throws {
        guard !running else { return }

        if let deviceID, let unit = engine.outputNode.audioUnit {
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
        }

        let streamFormat = AVAudioFormat(
            standardFormatWithSampleRate: Double(format.sampleRate),
            channels: AVAudioChannelCount(format.channels)
        )!

        let node = AVAudioSourceNode(format: streamFormat) { [weak self] _, _, frameCount, audioBufferList in
            guard let self else { return noErr }
            self.render(frames: Int(frameCount), into: audioBufferList)
            return noErr
        }

        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: streamFormat)
        engine.mainMixerNode.outputVolume = max(0, min(1, volume))
        engine.prepare()
        try engine.start()

        source = node
        running = true
    }

    func stop() {
        guard running else { return }
        engine.stop()
        if let source { engine.detach(source) }
        source = nil
        running = false
        os_unfair_lock_lock(&lock)
        readIndex = 0
        writeIndex = 0
        os_unfair_lock_unlock(&lock)
    }

    func push(_ pcm: Data) {
        guard running else { return }
        pcm.withUnsafeBytes { raw in
            let samples = raw.bindMemory(to: Int16.self)
            os_unfair_lock_lock(&lock)
            defer { os_unfair_lock_unlock(&lock) }
            for sample in samples {
                let next = (writeIndex + 1) % capacity
                if next == readIndex { return }
                ring[writeIndex] = Float(sample) / 32768.0
                writeIndex = next
            }
        }
    }

    private func render(frames: Int, into audioBufferList: UnsafeMutablePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
        let channels = format.channels

        os_unfair_lock_lock(&lock)
        defer { os_unfair_lock_unlock(&lock) }

        for frame in 0..<frames {
            for ch in 0..<channels {
                var value: Float = 0
                if readIndex != writeIndex {
                    value = ring[readIndex]
                    readIndex = (readIndex + 1) % capacity
                }
                if ch < buffers.count,
                   let data = buffers[ch].mData?.assumingMemoryBound(to: Float.self) {
                    data[frame] = value
                }
            }
        }
    }
}
