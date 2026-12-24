import AVFoundation
import CoreAudio
import Foundation

/// Plays audio streamed UP from the phone (microphone or playback capture)
/// with a jitter buffer and smooth ±0.2% clock-drift compensation.
final class UpstreamPlayer: @unchecked Sendable {
    let sampleRate: Int
    let channels: Int
    let targetMs: Int

    var onLevel: (@Sendable (Float) -> Void)?

    private let engine = AVAudioEngine()
    private var node: AVAudioSourceNode?
    private var running = false

    private let ring: UnsafeMutablePointer<Float>
    private let capacity: Int
    private var writeIndex = 0
    private var readIndex = 0
    private var count = 0
    private var fraction = 0.0
    private var speed = 1.0
    private var primed = false
    private var lock = os_unfair_lock_s()

    private(set) var underruns = 0
    private(set) var overruns = 0

    static let maxDeviation = 0.002
    static let deadZoneMs = 4

    init(sampleRate: Int, channels: Int, targetMs: Int = 60) {
        self.sampleRate = sampleRate
        self.channels = max(1, min(2, channels))
        self.targetMs = targetMs
        self.capacity = sampleRate * self.channels * 2
        self.ring = .allocate(capacity: capacity)
        self.ring.initialize(repeating: 0, count: capacity)
    }

    deinit {
        stop()
        ring.deallocate()
    }

    var volume: Float = 1.0 {
        didSet { engine.mainMixerNode.outputVolume = max(0, min(1, volume)) }
    }

    var bufferedMs: Int {
        os_unfair_lock_lock(&lock); defer { os_unfair_lock_unlock(&lock) }
        return count / channels * 1000 / sampleRate
    }

    var currentSpeed: Double {
        os_unfair_lock_lock(&lock); defer { os_unfair_lock_unlock(&lock) }
        return speed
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

        let format = AVAudioFormat(
            standardFormatWithSampleRate: Double(sampleRate),
            channels: AVAudioChannelCount(channels)
        )!
        let node = AVAudioSourceNode(format: format) { [weak self] _, _, frameCount, bufferList in
            self?.render(frames: Int(frameCount), into: bufferList)
            return noErr
        }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = max(0, min(1, volume))
        engine.prepare()
        try engine.start()
        self.node = node
        running = true
    }

    func stop() {
        guard running else { return }
        engine.stop()
        if let node { engine.detach(node) }
        node = nil
        running = false
    }

    func push(_ pcm: Data) {
        var peak: Int16 = 0
        pcm.withUnsafeBytes { raw in
            let samples = raw.bindMemory(to: Int16.self)
            os_unfair_lock_lock(&lock)
            defer { os_unfair_lock_unlock(&lock) }
            for sample in samples {
                if count == capacity {
                    readIndex = (readIndex + 1) % capacity
                    count -= 1
                }
                ring[writeIndex] = Float(sample) / 32768.0
                writeIndex = (writeIndex + 1) % capacity
                count += 1
                let mag = sample == .min ? .max : abs(sample)
                if mag > peak { peak = mag }
            }
            let targetSamples = targetMs * sampleRate / 1000 * channels
            if count > targetSamples * 4 {
                let drop = count - targetSamples
                readIndex = (readIndex + drop) % capacity
                count -= drop
                overruns += 1
            }
            speed = Self.speed(bufferedMs: count / channels * 1000 / sampleRate, targetMs: targetMs)
        }
        onLevel?(Float(peak) / 32768.0)
    }

    static func speed(bufferedMs: Int, targetMs: Int) -> Double {
        let error = bufferedMs - targetMs
        guard abs(error) >= deadZoneMs, targetMs > 0 else { return 1.0 }
        let normalized = max(-1.0, min(1.0, Double(error) / Double(targetMs)))
        return 1.0 + normalized * maxDeviation
    }

    private func render(frames: Int, into bufferList: UnsafeMutablePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
        let left = buffers.count > 0 ? buffers[0].mData?.assumingMemoryBound(to: Float.self) : nil
        let right = channels > 1 && buffers.count > 1 ? buffers[1].mData?.assumingMemoryBound(to: Float.self) : nil

        os_unfair_lock_lock(&lock)
        defer { os_unfair_lock_unlock(&lock) }

        let targetSamples = targetMs * sampleRate / 1000 * channels
        if !primed && count >= targetSamples { primed = true }

        for frame in 0..<frames {
            guard primed, count >= channels * 2 else {
                if primed { underruns += 1; primed = false }
                left?[frame] = 0
                right?[frame] = 0
                continue
            }
            let next = (readIndex + channels) % capacity
            let t = Float(fraction)
            let a0 = ring[readIndex], b0 = ring[next]
            left?[frame] = a0 + (b0 - a0) * t
            if channels > 1 {
                let a1 = ring[(readIndex + 1) % capacity], b1 = ring[(next + 1) % capacity]
                right?[frame] = a1 + (b1 - a1) * t
            }
            fraction += speed
            while fraction >= 1 && count >= channels * 2 {
                readIndex = (readIndex + channels) % capacity
                count -= channels
                fraction -= 1
            }
        }
    }
}
