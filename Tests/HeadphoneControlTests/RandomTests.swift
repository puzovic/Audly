import HeadphoneLink
import SimulatedHeadphones
import Testing
@testable import HeadphoneControl

@MainActor
@Suite struct AnythingCanHappen {
    @Test(arguments: 0..<150) func recoversFromAnyOrderOfTrouble(seed: Int) {
        var dice = Dice(seed: seed)
        let bench = Bench([Sample.xm6, .xm5, .earbuds, .simple][seed % 4])
        let other = bench.otherDevice("Other")
        let questions = Array(bench.headset.replies.keys).sorted { $0.body.lexicographicallyPrecedes($1.body) }
        var asked = 0, answered = 0
        bench.controller.panelOpened()
        for _ in 0..<60 {
            trouble(bench, other, questions, &dice, asked: &asked) { answered += 1 }
            bench.schedule.advance([0.001, 0.02, 0.3, 2, 12].randomElement(using: &dice)!)
        }

        bench.headset.silent = []
        bench.headset.silentOnce = []
        bench.headset.ignoresWrites = false
        bench.headset.isDead = false
        bench.headset.applyDelay = 0
        bench.device.refusesConnections = false
        bench.device.isOn = true
        bench.bluetooth.devices = [bench.device]
        bench.controller.panelClosed()
        bench.schedule.advance(40)
        #expect(bench.controller.phase == .idle && answered == asked, "every change gets its answer")
        let before = bench.headset.received.count
        bench.schedule.advance(60)
        #expect(bench.headset.received.count == before, "nothing goes on behind a closed panel")

        bench.controller.followsLoudness = true
        bench.connect()
        bench.schedule.advance(3)
        #expect(bench.controller.phase == .ready && bench.controller.notice == nil && bench.controller.shown == bench.controller.state)
        for on in [true, false] { #expect(bench.result { bench.controller.setDSEE(on, completion: $0) } == (bench.controller.state.dsee != nil)) }
        guard let kind = bench.controller.state.loudnessKind, bench.headset.replies[Message(.loudness(kind))] != nil else { return }
        let loops = bench.headset.count(.loudness(kind))
        bench.schedule.advance(20)
        #expect((8...11).contains(bench.headset.count(.loudness(kind)) - loops), "one loop")
    }

    private func trouble(_ bench: Bench, _ other: SimulatedDevice, _ questions: [Message], _ dice: inout Dice, asked: inout Int, answered: @escaping () -> Void) {
        let c = bench.controller
        func change(_ make: (@escaping (Bool) -> Void) -> Void) {
            asked += 1
            make { _ in answered() }
        }
        switch Int.random(in: 0..<18, using: &dice) {
        case 0: bench.device.turnOff()
        case 1, 2: bench.device.isOn = true
        case 3: bench.device.drop()
        case 4: bench.headset.isDead.toggle()
        case 5: bench.device.refusesConnections.toggle()
        case 6: bench.headset.silent = Set(questions.shuffled(using: &dice).prefix(Int.random(in: 0...6, using: &dice)))
        case 7: bench.headset.ignoresWrites.toggle()
        case 8: bench.headset.applyDelay = [0, 0.3, 1.2].randomElement(using: &dice)!
        case 9: c.panelClosed()
        case 10: c.panelOpened()
        case 11: c.disconnect()
        case 12: bench.bluetooth.devices = [[bench.device], [other], [other, bench.device], []].randomElement(using: &dice)!
        case 13: c.followsLoudness.toggle()
        case 14: change { c.setListeningMode(ListeningMode.allCases.randomElement(using: &dice)!, completion: $0) }
        case 15: change { c.setTouchPanel(Bool.random(using: &dice), completion: $0) }
        case 16: change { c.setEqualizerCurve((0..<(c.state.equalizerLayout?.bandCount ?? 6)).map { _ in Int.random(in: -9...9, using: &dice) }, completion: $0) }
        default: change { c.setNoiseControl(.init(mode: .ambient, level: Int.random(in: 1...20, using: &dice), focusOnVoice: false), completion: $0) }
        }
    }

    @Test func survivesDamagedMessages() {
        var dice = Dice(seed: 1)
        let known = [Sample.xm6, .xm5, .earbuds, .simple].flatMap(\.exchanges).map(\.answer)
        for _ in 0..<1500 {
            var state = HeadphoneState()
            for _ in 0..<40 {
                var body = known.randomElement(using: &dice)!
                for _ in 0..<Int.random(in: 0...3, using: &dice) { body[Int.random(in: 0..<body.count, using: &dice)] = UInt8.random(in: 0...255, using: &dice) }
                if Bool.random(using: &dice) { body = Array(body.prefix(Int.random(in: 0...body.count, using: &dice))) }
                state.apply(.one, body)
                state.apply(.two, body)
                _ = (state.detailReads, state.namedSettingReads, state.equalizerLabels, state.listeningMode)
                if let layout = state.equalizerLayout {
                    _ = Command.setEqualizerCurve(Array(repeating: 999, count: layout.bandCount), in: EqualizerPreset.manual, layout: layout)
                }
            }
            var reader = FrameReader()
            _ = reader.feed((0..<200).map { _ in [0x3E, 0x3C, 0x3D, UInt8.random(in: 0...255, using: &dice)].randomElement(using: &dice)! })
        }
    }
}
