import HeadphoneLink

enum Feature {
    case noise, equalizer, dsee, listening, speakToChat, speakToChatDetails, autoOff, devices
    case autoPause, headGestures, noiseButton, sidetone, touchPanel, voiceGuidance, voiceGuidanceVolume, loudness
}

struct Change {
    typealias Work = (_ done: @escaping (_ problem: String?) -> Void) -> Void

    let feature: Feature
    let preview: (inout HeadphoneState) -> Void
    let work: Work
    let check: [Command]
    let isDone: (HeadphoneState) -> Bool
    var undo: ((_ done: @escaping () -> Void) -> Void)?
    let completion: ((Bool) -> Void)?
}

@MainActor
final class Changes {
    private(set) var notice: String?
    var isBusy: Bool { !running.isEmpty }
    var onUpdate: () -> Void = {}

    private static let secondLook = 0.5
    private static let refusal = "The headphones didn't accept that change."

    private let connection: Connection
    private let schedule: Schedule
    private var running: [Feature: Change] = [:]
    private var waiting: [Feature: Change] = [:]
    private var doubt: ((HeadphoneState) -> Bool)?
    private var round = 0

    init(connection: Connection, schedule: Schedule) {
        self.connection = connection
        self.schedule = schedule
    }

    func preview(_ state: HeadphoneState) -> HeadphoneState {
        var preview = state
        running.values.forEach { $0.preview(&preview) }
        waiting.values.forEach { $0.preview(&preview) }
        return preview
    }

    func make(_ change: Change) {
        notice = nil
        doubt = nil
        if running[change.feature] == nil {
            run(change)
        } else {
            waiting.updateValue(change, forKey: change.feature)?.completion?(false)
        }
        onUpdate()
    }

    func later(_ seconds: Double, _ action: @escaping () -> Void) {
        let round = round
        schedule.after(seconds) { [weak self] in
            if round == self?.round { action() }
        }
    }

    func noteState() {
        guard let doubt, doubt(connection.state) else { return }
        self.doubt = nil
        notice = nil
    }

    func abandon() {
        guard !running.isEmpty || !waiting.isEmpty || notice != nil else { return }
        round += 1
        let left = Array(running.values) + Array(waiting.values)
        running = [:]
        waiting = [:]
        notice = nil
        doubt = nil
        left.forEach { $0.completion?(false) }
    }

    private func run(_ change: Change) {
        running[change.feature] = change
        let round = round
        change.work { [weak self] problem in
            guard let self, round == self.round else { return }
            settle(change, problem: problem, looksAgain: true)
        }
    }

    private func settle(_ change: Change, problem: String?, looksAgain: Bool) {
        let isDone = change.isDone(connection.state)
        if let next = waiting.removeValue(forKey: change.feature) {
            change.completion?(isDone)
            run(next)
            return onUpdate()
        }
        if isDone { return finish(change, notice: nil) }
        if problem == nil, looksAgain {
            return later(Self.secondLook) { [weak self] in
                self?.connection.ask(change.check) { _ in self?.settle(change, problem: nil, looksAgain: false) }
            }
        }
        guard let undo = change.undo else { return finish(change, notice: problem ?? Self.refusal) }
        undo { [weak self] in self?.finish(change, notice: problem ?? Self.refusal) }
    }

    private func finish(_ change: Change, notice: String?) {
        running[change.feature] = nil
        if let next = waiting.removeValue(forKey: change.feature) {
            run(next)
        } else if let notice {
            self.notice = notice
            doubt = change.isDone
        }
        onUpdate()
        change.completion?(notice == nil)
    }
}
