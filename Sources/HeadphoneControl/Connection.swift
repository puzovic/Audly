import HeadphoneLink
import os

@MainActor
package final class Connection {
    package enum Phase: Equatable {
        case idle, permissionNeeded, notConnected, connecting, ready
        case failed(String)
    }

    private(set) var phase = Phase.idle
    private(set) var unanswered: Set<Command> = []
    var state = HeadphoneState()
    var onUpdate: () -> Void = {}
    var log: (String) -> Void = { _ in }

    private static let searchInterval = 3.0
    private static let askAgainAfter = 10.0
    private static let attempts = 3
    private static let retryDelay = 0.7
    private static let reconnectDelay = 1.0
    private static let lossesAllowed = 3
    private static let lossWindow = 60.0

    private let bluetooth: Bluetooth
    private let schedule: Schedule
    private let logger: Logger
    private var session: Session?
    private var waiting: Appointment?
    private var isWaitingForAccess = false
    private var isAskingAgain = false
    private var asked: Set<Command> = []
    private var servicesAskedAt: [String: Double] = [:]
    private var outdatedServices: Set<String> = []
    private var rejected: [(id: String, message: String)] = []
    private var losses: [Double] = []

    init(bluetooth: Bluetooth, schedule: Schedule, logger: Logger) {
        self.bluetooth = bluetooth
        self.schedule = schedule
        self.logger = logger
    }

    func start() {
        switch phase {
        case .connecting: return
        case .ready: return askAgain()
        case .idle, .permissionNeeded, .notConnected, .failed: break
        }
        rejected = []
        losses = []
        checkAccess()
    }

    func stop() {
        isWaitingForAccess = false
        waiting?.cancel()
        waiting = nil
        closeSession()
        enter(.idle)
    }

    func ask(_ commands: [Command], then: @escaping (_ unanswered: [Command]) -> Void) {
        session?.ask(commands, then: then)
    }

    private func enter(_ phase: Phase) {
        guard phase != self.phase else { return }
        self.phase = phase
        onUpdate()
    }

    private func wait(_ seconds: Double, then: @escaping (Connection) -> Void) {
        waiting?.cancel()
        waiting = schedule.after(seconds) { [weak self] in
            guard let self else { return }
            waiting = nil
            then(self)
        }
    }

    private func closeSession() {
        let old = session
        session = nil
        old?.close()
    }
}

extension Connection {
    private func checkAccess() {
        switch bluetooth.access {
        case .allowed: search()
        case .undecided:
            enter(.connecting)
            isWaitingForAccess = true
            bluetooth.askForAccess { [weak self] in
                guard let self, isWaitingForAccess else { return }
                isWaitingForAccess = false
                checkAccess()
            }
        case .denied:
            enter(.permissionNeeded)
            wait(Self.searchInterval) { $0.checkAccess() }
        }
    }

    private func search() {
        let devices = bluetooth.connectedDevices()
        let present = Set(devices.map(\.id))
        servicesAskedAt = servicesAskedAt.filter { present.contains($0.key) }
        rejected.removeAll { !present.contains($0.id) }
        let candidates = devices.filter { device in !rejected.contains { $0.id == device.id } }

        if let device = candidates.first(where: { $0.service == .current && !outdatedServices.contains($0.id) }) { return open(device) }

        let due = candidates.filter { device in
            guard !outdatedServices.contains(device.id), let last = servicesAskedAt[device.id] else { return true }
            return schedule.now - last >= Self.askAgainAfter
        }
        if !due.isEmpty {
            if phase != .notConnected { enter(.connecting) }
            for device in due {
                servicesAskedAt[device.id] = schedule.now
                outdatedServices.remove(device.id)
                device.refreshServices()
            }
            return wait(Self.searchInterval) { $0.search() }
        }

        if let first = rejected.first { return fail(first.message) }
        if let old = candidates.first(where: { $0.service == .older }) { return fail(Self.tooOld(old.name)) }
        enter(.notConnected)
        wait(Self.searchInterval) { $0.search() }
    }

    private func fail(_ message: String) {
        enter(.failed(message))
        waitForOtherDevices(than: deviceIDs)
    }

    private var deviceIDs: Set<String> { Set(bluetooth.connectedDevices().map(\.id)) }

    private func waitForOtherDevices(than before: Set<String>) {
        wait(Self.searchInterval) { connection in
            if connection.deviceIDs == before { return connection.waitForOtherDevices(than: before) }
            connection.search()
        }
    }

    private func reject(_ device: HeadphoneDevice, _ message: String) {
        closeSession()
        rejected.append((device.id, message))
        search()
    }

    private static func tooOld(_ name: String?) -> String {
        "\(name.map { "The \($0)" } ?? "This model") uses Sony's older protocol, which Audly doesn't support."
    }
}

extension Connection {
    private func open(_ device: HeadphoneDevice, attempt: Int = 1) {
        enter(.connecting)
        state = HeadphoneState()
        asked = []
        unanswered = []
        isAskingAgain = false
        let session = Session(channel: device.makeChannel(), schedule: schedule)
        self.session = session
        session.onSend = { [weak self] in self?.log("> " + Self.hex($0)) }
        session.onMessage = { [weak self] table, body in
            guard let self else { return }
            log("< T\(table == .one ? 1 : 2) " + Self.hex(body))
            state.apply(table, body)
            onUpdate()
        }
        session.onLost = { [weak self] in self?.lost(device, $0) }
        session.open { [weak self] failure in
            guard let self else { return }
            guard let failure else { return identify(device) }
            let line = "open attempt \(attempt) failed: \(failure)"
            log(line)
            logger.notice("\(line, privacy: .public)")
            closeSession()
            if attempt < Self.attempts { return wait(Self.retryDelay) { $0.open(device, attempt: attempt + 1) } }
            outdatedServices.insert(device.id)
            reject(device, "Couldn't connect. If Sony's app is open on your phone, close it: the headphones accept one controller at a time.")
        }
    }

    private func lost(_ device: HeadphoneDevice, _ message: String) {
        log("connection lost: \(message)")
        logger.notice("connection lost: \(message, privacy: .public)")
        closeSession()
        losses = losses.filter { schedule.now - $0 < Self.lossWindow } + [schedule.now]
        if losses.count > Self.lossesAllowed { return reject(device, message) }
        enter(.connecting)
        wait(Self.reconnectDelay) { $0.search() }
    }

    private func identify(_ device: HeadphoneDevice) {
        session?.ask([.hello], tries: 2) { [weak self] unanswered in
            guard let self else { return }
            guard unanswered.isEmpty else { return reject(device, "The headphones didn't answer. Turn them off and on again.") }
            guard state.speaksKnownProtocol else { return reject(device, Self.tooOld(nil)) }
            readModel(device)
        }
    }

    private func readModel(_ device: HeadphoneDevice) {
        session?.ask([.introduction, .model], tries: 2) { [weak self] _ in
            guard let self else { return }
            guard let model = state.model.map(Model.init) else { return reject(device, "The headphones didn't say which model they are.") }
            switch model.support {
            case .tested, .untested: readFunctions(device)
            case .tooOld: reject(device, Self.tooOld(model.name))
            case .unknown: reject(device, "Audly is made for Sony headphones and earbuds, and doesn't know the \(model.name).")
            }
        }
    }

    private func readFunctions(_ device: HeadphoneDevice) {
        let questions: [Command] = [.firmware, .functions] + (state.hasTableTwo ? [.functionsTableTwo] : [])
        session?.ask(questions, tries: 2) { [weak self] unanswered in
            guard let self else { return }
            guard !unanswered.contains(.functions) else { return reject(device, "The headphones didn't say what they can do.") }
            self.unanswered = Set(unanswered)
            readDetails { connection in
                connection.enter(.ready)
                connection.wait(Self.reconnectDelay) { $0.askAgain() }
            }
        }
    }

    private func readDetails(then: @escaping (Connection) -> Void) {
        let questions = (state.detailReads + state.namedSettingReads).filter { !asked.contains($0) }
        guard !questions.isEmpty else { return then(self) }
        asked.formUnion(questions)
        session?.ask(questions) { [weak self] unanswered in
            guard let self else { return }
            self.unanswered.formUnion(unanswered)
            readDetails(then: then)
        }
    }

    private func askAgain() {
        let questions = Array(unanswered)
        guard !questions.isEmpty, !isAskingAgain else { return }
        isAskingAgain = true
        session?.ask(questions) { [weak self] unanswered in
            guard let self else { return }
            self.unanswered = Set(unanswered)
            readDetails {
                $0.isAskingAgain = false
                $0.onUpdate()
            }
        }
    }

    static func hex(_ bytes: [UInt8]) -> String {
        let digits = Array("0123456789ABCDEF")
        return bytes.map { String([digits[Int($0 >> 4)], digits[Int($0 & 15)]]) }.joined(separator: " ")
    }
}
