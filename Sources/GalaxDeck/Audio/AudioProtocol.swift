import CoreAudio
import Foundation

struct AudioStreamFormat: Equatable, Sendable {
    var sampleRate: Int = 48000
    var channels: Int = 2
    var blockFrames: Int = 480 // 10 ms at 48 kHz
    var content: String? = "loopback"

    var bytesPerFrame: Int { channels * 2 }
    var blockBytes: Int { blockFrames * bytesPerFrame }
}

enum AudioCaptureSourceKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case blackhole = "device"      // PRIMARY: BlackHole 2ch (Microphone permission only, no recording dot)
    case system = "system"         // Fallback: ScreenCaptureKit system mix (no install needed)
    case microphone = "microphone" // Mac microphone -> phone

    var id: String { rawValue }

    var isMicrophone: Bool { self == .microphone }
    var needsMicrophonePermission: Bool { self != .system }

    var title: String {
        switch self {
        case .blackhole: return "BlackHole 2ch"
        case .system: return "Screen Recording"
        case .microphone: return "Mac Mic"
        }
    }

    var shortTitle: String {
        switch self {
        case .blackhole: return "BlackHole"
        case .system: return "System Mix"
        case .microphone: return "Mac Mic"
        }
    }

    var symbol: String {
        switch self {
        case .blackhole: return "cable.connector"
        case .system: return "rectangle.dashed.badge.record"
        case .microphone: return "mic.fill"
        }
    }

    var wireContent: String {
        switch self {
        case .blackhole: return "loopback"
        case .system: return "system"
        case .microphone: return "mic"
        }
    }

    var summary: String {
        switch self {
        case .blackhole:
            return "Primary low-overhead path using BlackHole 2ch (Microphone permission only, no purple Screen Recording indicator)."
        case .system:
            return "Reads Mac system audio directly via ScreenCaptureKit. Nothing to install, shows the purple recording indicator."
        case .microphone:
            return "Sends your Mac's microphone straight to the phone (walkie-talkie / remote mic)."
        }
    }
}

enum AudioUpSource: String, Codable, CaseIterable, Identifiable, Sendable {
    case off = "off"
    case mic = "mic"
    case playback = "playback"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: return "Off"
        case .mic: return "Phone Mic"
        case .playback: return "Phone Audio"
        }
    }

    var symbol: String {
        switch self {
        case .off: return "mic.slash"
        case .mic: return "mic.fill"
        case .playback: return "speaker.wave.2.fill"
        }
    }
}

struct AudioStreamMode: Equatable, Codable, Sendable {
    var down: Bool = true
    var up: AudioUpSource = .off
}

struct AudioControlMessage: Codable, Sendable {
    enum Kind {
        static let mode = "mode"
        static let setMode = "set_mode"
        static let refused = "refused"
    }

    let t: String
    var down: Bool? = nil
    var up: String? = nil
    var upRate: Int? = nil
    var upCh: Int? = nil
    var reason: String? = nil

    var streamMode: AudioStreamMode {
        AudioStreamMode(down: down ?? true, up: up.flatMap(AudioUpSource.init(rawValue:)) ?? .off)
    }

    static func setMode(_ mode: AudioStreamMode) -> AudioControlMessage {
        AudioControlMessage(t: Kind.setMode, down: mode.down, up: mode.up.rawValue)
    }

    static func refused(_ reason: String) -> AudioControlMessage {
        AudioControlMessage(t: Kind.refused, reason: reason)
    }
}

protocol AudioSource: AnyObject, Sendable {
    var format: AudioStreamFormat { get }
    var onBlock: (@Sendable (Data) -> Void)? { get set }
    var onLevel: (@Sendable (Float) -> Void)? { get set }
    var onFailure: (@Sendable (Error) -> Void)? { get set }
    func start() throws
    func stop()
}

struct AudioDeviceInfo: Identifiable, Hashable, Sendable {
    let id: AudioDeviceID
    let name: String
    let channels: Int
    let sampleRate: Int

    var isBlackHole: Bool { name.localizedCaseInsensitiveContains("blackhole") }

    var isLoopback: Bool {
        let lower = name.lowercased()
        return ["blackhole", "loopback", "soundflower", "vb-cable", "zoomaudiodevice",
                "teams audio", "aggregate", "multi-output", "eqmac"].contains { lower.contains($0) }
    }
}

enum AudioDevices {
    static func inputDevices() -> [AudioDeviceInfo] {
        allDeviceIDs().compactMap { id in
            let ch = channelCount(id, scope: kAudioObjectPropertyScopeInput)
            guard ch > 0 else { return nil }
            return AudioDeviceInfo(
                id: id,
                name: name(of: id) ?? "Device \(id)",
                channels: ch,
                sampleRate: nominalRate(id)
            )
        }
    }

    static func outputDevices(includeLoopback: Bool = true) -> [AudioDeviceInfo] {
        allDeviceIDs().compactMap { id in
            let ch = channelCount(id, scope: kAudioObjectPropertyScopeOutput)
            guard ch > 0 else { return nil }
            let devName = name(of: id) ?? "Device \(id)"
            if !includeLoopback && devName.localizedCaseInsensitiveContains("blackhole") {
                return nil
            }
            return AudioDeviceInfo(
                id: id,
                name: devName,
                channels: ch,
                sampleRate: nominalRate(id)
            )
        }
    }

    static func preferredBlackHole() -> AudioDeviceInfo? {
        inputDevices().first(where: \.isBlackHole)
    }

    static func microphones(from devices: [AudioDeviceInfo]? = nil) -> [AudioDeviceInfo] {
        (devices ?? inputDevices()).filter { !$0.isLoopback }
    }

    static func preferredMicrophone(from devices: [AudioDeviceInfo]? = nil) -> AudioDeviceInfo? {
        let mics = microphones(from: devices)
        if let id = defaultDevice(selector: kAudioHardwarePropertyDefaultInputDevice),
           let match = mics.first(where: { $0.id == id }) {
            return match
        }
        return mics.first
    }

    static func defaultOutput() -> AudioDeviceID? {
        defaultDevice(selector: kAudioHardwarePropertyDefaultOutputDevice)
    }

    static func defaultInput() -> AudioDeviceID? {
        defaultDevice(selector: kAudioHardwarePropertyDefaultInputDevice)
    }

    static func name(of id: AudioDeviceID) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr,
              let value else { return nil }
        return value.takeRetainedValue() as String
    }

    static func nominalRate(_ id: AudioDeviceID) -> Int {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyNominalSampleRate,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var rate: Float64 = 0
        var size = UInt32(MemoryLayout<Float64>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &rate) == noErr else { return 48000 }
        return Int(rate.rounded())
    }

    private static func defaultDevice(selector: AudioObjectPropertySelector) -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr,
              id != 0 else { return nil }
        return id
    }

    private static func allDeviceIDs() -> [AudioDeviceID] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr,
              size > 0 else { return [] }
        let count = Int(size) / MemoryLayout<AudioDeviceID>.size
        var ids = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &ids) == noErr else {
            return []
        }
        return ids
    }

    private static func channelCount(_ id: AudioDeviceID, scope: AudioObjectPropertyScope) -> Int {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr, size > 0 else { return 0 }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, raw) == noErr else { return 0 }
        let list = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        return list.reduce(0) { $0 + Int($1.mNumberChannels) }
    }
}

/// Wire constants matching Tethertone protocol v1 (big-endian 8-byte header, little-endian PCM).
enum AudioProto {
    static let version = 1
    static let headerSize = 8
    static let maxPayload = 65535
    static let port: UInt16 = 47896

    static let audio: UInt8 = 0
    static let ping: UInt8 = 1
    static let pong: UInt8 = 2
    static let stats: UInt8 = 3
    static let bye: UInt8 = 4
    static let control: UInt8 = 5

    static let capDuplex = "duplex"

    static func encodeHeader(type: UInt8, flags: UInt8 = 0, length: Int, seq: UInt32) -> Data {
        var data = Data(capacity: headerSize)
        data.append(type)
        data.append(flags)
        data.append(UInt8((length >> 8) & 0xFF))
        data.append(UInt8(length & 0xFF))
        data.append(UInt8((seq >> 24) & 0xFF))
        data.append(UInt8((seq >> 16) & 0xFF))
        data.append(UInt8((seq >> 8) & 0xFF))
        data.append(UInt8(seq & 0xFF))
        return data
    }

    static func decodeHeader(_ data: Data) -> (type: UInt8, flags: UInt8, length: Int, seq: UInt32)? {
        guard data.count >= headerSize else { return nil }
        let b = [UInt8](data.prefix(headerSize))
        let length = Int(b[2]) << 8 | Int(b[3])
        let seq = UInt32(b[4]) << 24 | UInt32(b[5]) << 16 | UInt32(b[6]) << 8 | UInt32(b[7])
        return (b[0], b[1], length, seq)
    }

    static func frame(type: UInt8, payload: Data, seq: UInt32) -> Data {
        var out = encodeHeader(type: type, length: payload.count, seq: seq)
        out.append(payload)
        return out
    }

    static func putU64BE(_ value: UInt64) -> Data {
        var data = Data(capacity: 8)
        for shift in stride(from: 56, through: 0, by: -8) {
            data.append(UInt8((value >> UInt64(shift)) & 0xFF))
        }
        return data
    }

    static func monotonicMicros() -> UInt64 {
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        let nanos = mach_absolute_time() &* UInt64(timebase.numer) / UInt64(timebase.denom)
        return nanos / 1000
    }
}

struct AudioHello: Codable, Sendable {
    let v: Int
    let role: String?
    let token: String
    let name: String
    let caps: [String]?
}

struct AudioWelcome: Codable, Sendable {
    let v: Int
    let ok: Bool
    var rate: Int = 48000
    var ch: Int = 2
    var fmt: String = "pcm_s16le"
    var block: Int = 480
    var name: String = ""
    var err: String? = nil
    var caps: [String]? = nil
    var src: String? = nil

    static func reject(_ reason: String) -> AudioWelcome {
        AudioWelcome(v: AudioProto.version, ok: false, err: reason)
    }
}

struct AudioClientStats: Codable, Sendable {
    let bufMs: Int
    let under: Int
    let lost: Int
    let speed: Double
}

struct AudioClientSnapshot: Identifiable, Equatable, Sendable {
    let id: ObjectIdentifier
    var name: String
    var rttMs: Double
    var bufferMs: Int
    var underruns: Int
    var lost: Int
    var speed: Double
    var duplex: Bool = false
    var mode: AudioStreamMode = AudioStreamMode()
    var isUSB: Bool = false
}

struct AudioUpStreamInfo: Equatable, Sendable {
    let deviceName: String
    let source: AudioUpSource
    let sampleRate: Int
    let channels: Int
}
