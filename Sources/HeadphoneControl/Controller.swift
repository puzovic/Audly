import Combine
import Foundation
import HeadphoneLink
import os

@MainActor
package final class Controller: ObservableObject {
    package typealias Phase = Connection.Phase
    package typealias Completion = (_ worked: Bool) -> Void

    @Published package private(set) var phase = Phase.idle
    @Published package private(set) var shown = HeadphoneState()
    @Published package private(set) var notice: String?
    @Published package private(set) var finish: Finish?
    @Published package private(set) var model: Model?

    package static let testedFirmware = "3.1.5"
    package static let releaseDelay = 30.0
    private static let missingControls = "The headphones didn't report everything, so some controls are missing. Reopen this panel to ask again."

    package var state: HeadphoneState { connection.state }
    package var isClosing: Bool { bluetooth.isClosing }
    package var followsLoudness = false { didSet { update() } }
    package var log: (String) -> Void {
        get { connection.log }
        set { connection.log = newValue }
    }

    let connection: Connection
    let changes: Changes
    let schedule: Schedule
    private let bluetooth: Bluetooth
    private let memory: Memory
    private let loudness: LoudnessWatch
    private var releasing: Appointment?

    package init(bluetooth: Bluetooth, schedule: Schedule, memory: Memory) {
        self.bluetooth = bluetooth
        self.schedule = schedule
        self.memory = memory
        let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Audly", category: "connection")
        let connection = Connection(bluetooth: bluetooth, schedule: schedule, logger: logger)
        let changes = Changes(connection: connection, schedule: schedule)
        self.connection = connection
        self.changes = changes
        loudness = LoudnessWatch(connection: connection, schedule: schedule) { changes.isBusy }
        finish = memory.finish
        model = memory.model
        connection.onUpdate = { [weak self] in self?.update() }
        changes.onUpdate = { [weak self] in self?.update() }
    }

    package func connect() { connection.start() }

    package func disconnect() {
        releasing?.cancel()
        releasing = nil
        connection.stop()
    }

    package func panelOpened() {
        releasing?.cancel()
        releasing = nil
        connect()
    }

    package func panelClosed() {
        releasing?.cancel()
        releasing = schedule.after(Self.releaseDelay) { [weak self] in self?.disconnect() }
    }

    package func show(_ state: HeadphoneState, phase: Phase, notice: String? = nil, finish: Finish = .silver) {
        self.finish = finish
        model = state.model.map(Model.init)
        shown = state
        self.phase = phase
        self.notice = notice
    }

    private func update() {
        let isReady = connection.phase == .ready
        if isReady { changes.noteState() } else { changes.abandon() }
        loudness.kind = isReady && followsLoudness ? state.loudnessKind : nil
        rememberHeadphones()
        if isReady { publish(changes.preview(state), to: \.shown) }
        publish(connection.phase, to: \.phase)
        publish(changes.notice ?? (isReady && connection.unanswered.contains(where: \.revealsControl) ? Self.missingControls : nil), to: \.notice)
    }

    private func rememberHeadphones() {
        if let model = state.model.map(Model.init), [.tested, .untested].contains(model.support), model != self.model {
            self.model = model
            memory.model = model
        }
        if let code = state.colorCode {
            let finish = Finish(code: code) ?? .black
            if finish != self.finish {
                self.finish = finish
                memory.finish = finish
            }
        }
    }

    private func publish<Value: Equatable>(_ value: Value, to path: ReferenceWritableKeyPath<Controller, Value>) {
        if self[keyPath: path] != value { self[keyPath: path] = value }
    }
}
