import HeadphoneLink

@MainActor
final class Session {
    var onMessage: (Table, [UInt8]) -> Void = { _, _ in }
    var onLost: (String) -> Void = { _ in }
    var onSend: ([UInt8]) -> Void = { _ in }

    private static let tick = 0.2

    private let channel: Channel
    private let schedule: Schedule
    private let link: Link
    private var ticking: Appointment?
    private var isClosed = false

    init(channel: Channel, schedule: Schedule) {
        self.channel = channel
        self.schedule = schedule
        link = Link(clock: { MainActor.assumeIsolated { schedule.now } })
        link.write = { [weak self] bytes in
            self?.onSend(bytes)
            self?.channel.write(bytes)
        }
        link.onMessage = { [weak self] in self?.onMessage($0, $1) }
        link.onBroken = { [weak self] in self?.lose("The headphones stopped answering.") }
        channel.onData = { [weak self] in self?.receive($0) }
        channel.onClosed = { [weak self] in self?.lose("The connection to the headphones closed.") }
    }

    func open(then: @escaping (_ failure: String?) -> Void) {
        channel.onOpen = { [weak self] failure in
            guard let self, !isClosed else { return }
            if failure == nil { tick() }
            then(failure)
        }
        channel.open()
    }

    func close() {
        guard !isClosed else { return }
        isClosed = true
        ticking?.cancel()
        channel.close()
        link.close()
    }

    func ask(_ commands: [Command], tries: Int = 1, then: @escaping (_ unanswered: [Command]) -> Void) {
        guard !isClosed else { return }
        guard !commands.isEmpty else { return then([]) }
        var unanswered: [Command] = []
        var left = commands.count
        for command in commands {
            link.send(command) { [weak self] result in
                guard let self, !isClosed else { return }
                if case .failure = result { unanswered.append(command) }
                left -= 1
                guard left == 0 else { return }
                if unanswered.isEmpty || tries <= 1 { then(unanswered) } else { ask(unanswered, tries: tries - 1, then: then) }
            }
        }
    }

    private func receive(_ bytes: [UInt8]) {
        if !isClosed { link.receive(bytes) }
    }

    private func tick() {
        ticking = schedule.after(Self.tick) { [weak self] in
            guard let self, !isClosed else { return }
            link.tick()
            if !isClosed { tick() }
        }
    }

    private func lose(_ message: String) {
        guard !isClosed else { return }
        close()
        onLost(message)
    }
}
