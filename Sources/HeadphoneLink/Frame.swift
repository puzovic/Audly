public enum Table: UInt8, Sendable {
    case one = 0x0C
    case two = 0x0E
}

package struct Frame: Equatable {
    package static let ackType: UInt8 = 0x01

    package var type: UInt8
    package var sequence: UInt8
    package var body: [UInt8]

    package init(type: UInt8, sequence: UInt8, body: [UInt8]) {
        self.type = type
        self.sequence = sequence
        self.body = body
    }

    package var isAck: Bool { type == Frame.ackType }

    package func encoded() -> [UInt8] {
        let length = UInt32(body.count)
        var raw: [UInt8] = [type, sequence]
        raw += [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: length >> $0) }
        raw += body
        raw.append(raw.reduce(0, &+))

        var out: [UInt8] = [0x3E]
        for byte in raw {
            if (0x3C...0x3E).contains(byte) {
                out += [0x3D, byte & 0xEF]
            } else {
                out.append(byte)
            }
        }
        out.append(0x3C)
        return out
    }
}

package struct FrameReader {
    private var buffer: [UInt8] = []
    private var inFrame = false
    private var escaping = false

    package init() {}

    package mutating func feed(_ bytes: [UInt8]) -> [Frame] {
        var frames: [Frame] = []
        for byte in bytes {
            switch byte {
            case 0x3E:
                buffer = []
                inFrame = true
                escaping = false
            case 0x3C where inFrame:
                if !escaping, let frame = Self.parse(buffer) { frames.append(frame) }
                inFrame = false
            case 0x3D where inFrame:
                if escaping { inFrame = false } else { escaping = true }
            default:
                guard inFrame else { continue }
                if escaping {
                    let restored = byte | 0x10
                    guard byte & 0x10 == 0, (0x3C...0x3E).contains(restored) else { inFrame = false; continue }
                    buffer.append(restored)
                    escaping = false
                } else {
                    buffer.append(byte)
                }
                if buffer.count > 16_384 { inFrame = false }
            }
        }
        return frames
    }

    private static func parse(_ raw: [UInt8]) -> Frame? {
        guard raw.count >= 7, raw.dropLast().reduce(0, &+) == raw.last else { return nil }
        let length = raw[2..<6].reduce(0) { $0 << 8 | Int($1) }
        guard length == raw.count - 7, raw[1] <= 1 else { return nil }
        return Frame(type: raw[0], sequence: raw[1], body: Array(raw[6..<(raw.count - 1)]))
    }
}
