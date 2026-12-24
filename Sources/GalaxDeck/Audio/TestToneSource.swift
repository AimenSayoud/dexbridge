import Foundation

/// Quiet 440 Hz sine test tone generator (10 ms blocks) for testing the audio link
/// without needing BlackHole or Screen Recording permissions.
final class TestToneSource: AudioSource, @unchecked Sendable {
    let format = AudioStreamFormat(sampleRate: 48000, channels: 2, blockFrames: 480, content: "tone")
    var onBlock: (@Sendable (Data) -> Void)?
    var onLevel: (@Sendable (Float) -> Void)?
    var onFailure: (@Sendable (Error) -> Void)?

    private var timer: DispatchSourceTimer?
    private var phase = 0.0
    private let queue = DispatchQueue(label: "com.aymen.galaxdeck.testtone", qos: .userInteractive)

    func start() throws {
        stop()
        let t = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
        t.schedule(deadline: .now(), repeating: .milliseconds(10), leeway: .microseconds(500))
        t.setEventHandler { [weak self] in self?.emit() }
        t.resume()
        timer = t
    }

    func stop() {
        timer?.cancel()
        timer = nil
    }

    private func emit() {
        var block = Data(count: format.blockBytes)
        let step = 2.0 * Double.pi * 440.0 / Double(format.sampleRate)
        block.withUnsafeMutableBytes { raw in
            let samples = raw.bindMemory(to: Int16.self)
            for frame in 0..<format.blockFrames {
                let value = Int16(sin(phase) * 3200.0)
                phase += step
                samples[frame * 2] = value
                samples[frame * 2 + 1] = value
            }
        }
        if phase > 2.0 * .pi * 1000.0 {
            phase = phase.truncatingRemainder(dividingBy: 2.0 * .pi)
        }
        onBlock?(block)
        onLevel?(3200.0 / 32768.0)
    }
}
