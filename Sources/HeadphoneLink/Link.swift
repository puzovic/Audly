public enum LinkError: Error, Equatable {
    case refused
    case noAnswer
    case noReply
    case closed
}

public final class Link {
    public typealias Completion = (Result<Void, LinkError>) -> Void

    public var write: ([UInt8]) -> Void = { _ in }
    public var onMessage: (Table, [UInt8]) -> Void = { _, _ in }
    public var onBroken: () -> Void = {}

    public static let timeout = 3.0
    public static let replyTimeout = 1.5

    private struct InFlight {
        let command: Command
        let completion: Completion
        let sequence: UInt8
        var deadline: Double
        var acknowledged = false
        var replied = false
    }

    private let clock: () -> Double
    private var queue: [(Command, Completion)] = []
    private var inFlight: InFlight?
    private var sequence: UInt8 = 0
    private var reader = FrameReader()
    private var lastFrame: Frame?
    private var closed = false
    private var safety = Safety()

    public init(clock: @escaping () -> Double) { self.clock = clock }

    public var isIdle: Bool { inFlight == nil && queue.isEmpty }

    public func send(_ command: Command, completion: @escaping Completion = { _ in }) {
        guard !closed else { return completion(.failure(.closed)) }
        guard safety.allows(command) else { return completion(.failure(.refused)) }
        queue.append((command, completion))
        sendNext()
    }

    public func receive(_ bytes: [UInt8]) {
        for frame in reader.feed(bytes) where !closed { handle(frame) }
    }

    public func tick() {
        guard let current = inFlight, clock() >= current.deadline else { return }
        if current.acknowledged {
            finish(.failure(.noReply))
        } else {
            let waiting = stop()
            onBroken()
            waiting.forEach { $0(.failure(.noAnswer)) }
        }
    }

    public func close() { stop().forEach { $0(.failure(.closed)) } }

    private func stop() -> [Completion] {
        closed = true
        let waiting = [inFlight?.completion].compactMap { $0 } + queue.map(\.1)
        inFlight = nil
        queue = []
        return waiting
    }

    private func handle(_ frame: Frame) {
        if frame.isAck {
            guard var current = inFlight, !current.acknowledged, frame.sequence == 1 - current.sequence else { return }
            sequence = frame.sequence
            current.acknowledged = true
            current.deadline = clock() + Self.replyTimeout
            inFlight = current
            if current.command.isWrite || current.replied { finish(.success(())) }
            return
        }

        write(Frame(type: Frame.ackType, sequence: 1 - frame.sequence, body: []).encoded())
        guard frame != lastFrame else { return }
        lastFrame = frame
        guard let table = Table(rawValue: frame.type), !frame.body.isEmpty else { return }
        safety.observe(table, frame.body)
        onMessage(table, frame.body)

        guard var current = inFlight, current.command.table == table, frame.body[0] == current.command.replyOpcode,
              current.command.replySubtype == nil || (frame.body.count > 1 && frame.body[1] == current.command.replySubtype)
        else { return }
        current.replied = true
        inFlight = current
        if current.acknowledged { finish(.success(())) }
    }

    private func finish(_ result: Result<Void, LinkError>) {
        let completion = inFlight?.completion
        inFlight = nil
        completion?(result)
        sendNext()
    }

    private func sendNext() {
        guard !closed, inFlight == nil, !queue.isEmpty else { return }
        let (command, completion) = queue.removeFirst()
        inFlight = InFlight(command: command, completion: completion, sequence: sequence, deadline: clock() + Self.timeout)
        write(Frame(type: command.table.rawValue, sequence: sequence, body: command.body).encoded())
    }
}
