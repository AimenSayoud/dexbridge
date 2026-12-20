import Foundation

struct AudioStreamFormat: Equatable, Sendable {
    var sampleRate: Int = 48000
    var channels: Int = 2
    var blockFrames: Int = 480 // 10 ms at 48 kHz
    var content: String? = "system"

    var bytesPerFrame: Int { channels * 2 }
    var blockBytes: Int { blockFrames * bytesPerFrame }
}

protocol AudioSource: AnyObject, Sendable {
    var format: AudioStreamFormat { get }
    var onBlock: (@Sendable (Data) -> Void)? { get set }
    var onFailure: (@Sendable (Error) -> Void)? { get set }
    func start() throws
    func stop()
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

struct AudioClientSnapshot: Equatable, Sendable {
    var name: String
    var rttMs: Double
    var bufferMs: Int
    var underruns: Int
    var lost: Int
    var speed: Double
}
