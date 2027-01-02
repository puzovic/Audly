import HeadphoneLink

@MainActor
final class LoudnessWatch {
    var kind: UInt8? { didSet { if kind != oldValue { restart() } } }

    private static let interval = 2.0
    private static let longestInterval = 30.0

    private let connection: Connection
    private let schedule: Schedule
    private let isBusy: () -> Bool
    private var next: Appointment?
    private var round = 0
    private var misses = 0

    init(connection: Connection, schedule: Schedule, isBusy: @escaping () -> Bool) {
        self.connection = connection
        self.schedule = schedule
        self.isBusy = isBusy
    }

    private func restart() {
        next?.cancel()
        round += 1
        misses = 0
        ask()
    }

    private func ask() {
        guard let kind else { return }
        guard !isBusy() else { return wait() }
        let round = round
        connection.ask([.loudness(kind)]) { [weak self] unanswered in
            guard let self, round == self.round else { return }
            misses = unanswered.isEmpty ? 0 : misses + 1
            wait()
        }
    }

    private func wait() {
        let seconds = (0..<misses).reduce(Self.interval) { seconds, _ in min(seconds * 2, Self.longestInterval) }
        next = schedule.after(seconds) { [weak self] in self?.ask() }
    }
}
