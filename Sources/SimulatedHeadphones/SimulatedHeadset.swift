import HeadphoneControl
import HeadphoneLink

package struct Message: Hashable {
    package let table: Table
    package let body: [UInt8]

    package init(_ table: Table, _ hex: String) {
        self.table = table
        body = bytes(hex)
    }

    package init(_ table: Table, _ body: [UInt8]) {
        self.table = table
        self.body = body
    }

    package init(_ command: Command) {
        table = command.table
        body = command.body
    }
}

package func bytes(_ hex: String) -> [UInt8] { hex.split(separator: " ").compactMap { UInt8($0, radix: 16) } }

@MainActor
package final class SimulatedHeadset {
    package let schedule: SimulatedSchedule
    package var replies: [Message: [UInt8]]
    package var silent: Set<Message> = []
    package var silentOnce: Set<Message> = []
    package var ignoresWrites = false
    package var isDead = false
    package var applyDelay = 0.0
    package private(set) var received: [(time: Double, message: Message)] = []
    package var beforeWrite: (Message) -> Void = { _ in }

    private var reader = FrameReader()
    private var sequence: UInt8 = 0
    private var send: ([UInt8]) -> Void = { _ in }

    package init(schedule: SimulatedSchedule, replies: [Message: [UInt8]]) {
        self.schedule = schedule
        self.replies = replies
    }

    package func times(_ command: Command) -> [Double] { received.filter { $0.message == Message(command) }.map(\.time) }
    package func count(_ command: Command) -> Int { times(command).count }
    package var writes: [[UInt8]] { received.map(\.message).filter { isWrite($0) }.map(\.body) }

    package func connect(send: @escaping ([UInt8]) -> Void) {
        self.send = send
        reader = FrameReader()
        sequence = 0
    }

    package func receive(_ bytes: [UInt8]) {
        for frame in reader.feed(bytes) where !frame.isAck && !isDead {
            guard let table = Table(rawValue: frame.type) else { continue }
            let message = Message(table, frame.body)
            received.append((schedule.now, message))
            deliver(Frame(type: Frame.ackType, sequence: 1 - frame.sequence, body: []), after: 0.002)
            if isWrite(message) {
                beforeWrite(message)
                if !ignoresWrites { schedule.after(applyDelay) { [weak self] in self?.apply(message) } }
            } else if !silent.contains(message), silentOnce.remove(message) == nil, let reply = replies[message] {
                notify(table, reply)
            }
        }
    }

    package func notify(_ table: Table, _ body: [UInt8]) {
        deliver(Frame(type: table.rawValue, sequence: sequence, body: body), after: 0.004)
        sequence = 1 - sequence
    }

    private func deliver(_ frame: Frame, after delay: Double) {
        let send = send
        schedule.after(delay) { send(frame.encoded()) }
    }

    private func isWrite(_ message: Message) -> Bool {
        let opcode = message.body[0]
        switch message.table {
        case .one: return [0x28, 0x58, 0x68, 0x94, 0x98, 0xD8, 0xE8, 0xF8, 0xFC].contains(opcode)
        case .two: return [0x3C, 0x48, 0x58].contains(opcode)
        }
    }

    private func apply(_ message: Message) {
        let body = message.body
        if message.table == .two, body[0] == 0x58 { return notify(.two, [0x59] + body.dropFirst()) }
        guard let read = Self.read(for: message) else { return }
        if message.table == .one, body[0] == 0x58, body[3] == 0 {
            let old = replies[read] ?? body
            replies[read] = [old[0], old[1], body[2]] + old.dropFirst(3)
        } else if let old = replies[read] {
            replies[read] = [old[0]] + body.dropFirst()
        }
        guard let now = replies[read] else { return }
        notify(message.table, [now[0] + 2] + now.dropFirst())
    }

    private static func read(for message: Message) -> Message? {
        let body = message.body
        switch (message.table, body[0]) {
        case (.one, 0xFC): return Message(.one, [0xFA, body[1]])
        case (.one, 0x28), (.one, 0x58), (.one, 0x68), (.one, 0xD8), (.one, 0xE8), (.one, 0xF8), (.two, 0x48):
            return Message(message.table, [body[0] - 2, body[1]])
        default: return nil
        }
    }
}
