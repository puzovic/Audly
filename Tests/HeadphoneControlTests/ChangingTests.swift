import HeadphoneLink
import SimulatedHeadphones
import Testing
@testable import HeadphoneControl

@MainActor
@Suite struct Changing {
    private static let refusal = "The headphones didn't accept that change."

    @Test func showsAChangeAtOnceAndConfirmsIt() {
        let bench = Bench.ready()
        var worked: Bool?
        bench.controller.setDSEE(true) { worked = $0 }
        #expect(bench.controller.shown.dsee == true && bench.controller.state.dsee == false)
        bench.schedule.advance(1)
        #expect(worked == true && bench.controller.state.dsee == true && bench.controller.notice == nil)
        #expect(bench.headset.writes == [bytes("E8 01 01")])
    }

    @Test func everySettingReachesTheHeadphones() {
        let bench = Bench.ready()
        let c = bench.controller
        let changes: [(String, (@escaping (Bool) -> Void) -> Void)] = [
            ("ambient", { c.setNoiseControl(.init(mode: .ambient, level: 7, focusOnVoice: true), completion: $0) }),
            ("preset", { c.setEqualizerPreset(0x30, completion: $0) }), ("curve", { c.setEqualizerCurve([1, 2, 3, 0, 0, 0, 0, 0, -6, 6], completion: $0) }),
            ("pause", { c.setAutoPause(false, completion: $0) }), ("gestures", { c.setHeadGestures(true, completion: $0) }),
            ("button", { c.setNoiseButton(.ambientOff, completion: $0) }), ("sidetone", { c.setSidetone(false, completion: $0) }),
            ("guidance volume", { c.setVoiceGuidanceVolume(-2, completion: $0) }), ("guidance", { c.setVoiceGuidance(false, completion: $0) }),
            ("speak", { c.setSpeakToChat(true, completion: $0) }),
            ("speak details", { c.setSpeakToChatDetails(.init(sensitivity: .low, duration: .long), completion: $0) }),
            ("auto off", { c.setAutoOff(.init(current: .never, lastTimer: .fiveMinutes), completion: $0) }), ("touch panel", { c.setTouchPanel(false, completion: $0) }),
            ("background", { c.setListeningMode(.backgroundMusic, room: .livingRoom, completion: $0) }), ("cinema", { c.setListeningMode(.cinema, completion: $0) }),
            ("standard", { c.setListeningMode(.standard, completion: $0) }),
        ]
        for (name, change) in changes { #expect(bench.result(of: change) == true, "\(name)") }
        #expect(c.shown.listeningMode == .standard && c.shown.voiceGuidanceVolume == -2 && c.shown.touchPanel == false && c.notice == nil)
    }

    @Test func putsBackARefusedChangeAndSaysSo() {
        let bench = Bench.ready()
        bench.headset.ignoresWrites = true
        #expect(bench.result { bench.controller.setDSEE(true, completion: $0) } == false)
        #expect(bench.controller.shown.dsee == false && bench.controller.notice == Self.refusal)
        bench.headset.ignoresWrites = false
        #expect(bench.result { bench.controller.setDSEE(true, completion: $0) } == true && bench.controller.notice == nil)
    }

    @Test func waitsForAChangeThatTakesAMoment() {
        let bench = Bench.ready()
        var notices: [String?] = []
        let watching = bench.controller.$notice.dropFirst().sink { notices.append($0) }
        bench.headset.applyDelay = 0.3
        #expect(bench.result { bench.controller.setDSEE(true, completion: $0) } == true && notices.isEmpty)
        bench.headset.applyDelay = 2
        #expect(bench.result { bench.controller.setDSEE(false, completion: $0) } == false && notices == [Self.refusal])
        bench.schedule.advance(2)
        #expect(bench.controller.shown.dsee == false && bench.controller.notice == nil, "the message goes away once the change is seen")
        _ = watching
    }

    @Test func aLostConnectionIsNotARefusedChange() {
        let bench = Bench.ready()
        var notices: [String?] = [], worked: Bool?
        let watching = bench.controller.$notice.dropFirst().sink { notices.append($0) }
        bench.headset.silent = [Message(.dsee)]
        bench.controller.setDSEE(true) { worked = $0 }
        bench.schedule.advance(0.3)
        bench.device.turnOff()
        #expect(worked == false && bench.controller.phase == .connecting)
        bench.schedule.advance(10)
        #expect(notices.isEmpty)
        _ = watching
    }

    @Test func sendsOnlyTheLastOfManyQuickChanges() {
        let bench = Bench.ready()
        for level in 1...20 { bench.controller.setNoiseControl(.init(mode: .ambient, level: level, focusOnVoice: false)) }
        #expect(bench.controller.shown.noiseControl?.level == 20)
        bench.schedule.advance(2)
        #expect(bench.headset.writes.map { $0[6] } == [1, 20] && bench.controller.state.noiseControl?.level == 20)
    }

    @Test func showsOtherNewsWhileAChangeIsRunning() {
        let bench = Bench.ready()
        bench.headset.silent = [Message(.dsee)]
        bench.controller.setDSEE(true)
        bench.headset.notify(.one, bytes("25 00 0A 00"))
        bench.schedule.advance(0.1)
        #expect(bench.controller.shown.dsee == true && bench.controller.shown.battery?.percent == 10)
    }

    @Test func aRefusedListeningModeBringsBackTheOldOne() {
        for ignoresTheSwitch in [false, true] {
            let bench = Bench.ready()
            #expect(bench.result { bench.controller.setListeningMode(.cinema, completion: $0) } == true)
            if ignoresTheSwitch {
                bench.headset.beforeWrite = { bench.headset.ignoresWrites = $0.body.starts(with: [0xE8, 0x09, 0x00]) }
            } else {
                bench.headset.replies[Message(.backgroundMusicAvailable(.withErrorCode))] = bytes("E3 09 01")
            }
            #expect(bench.result { bench.controller.setListeningMode(.backgroundMusic, completion: $0) } == false)
            #expect(bench.controller.shown.listeningMode == .cinema && bench.headset.replies[Message(.cinema)] == bytes("E7 04 00"))
            #expect(bench.controller.notice?.contains(ignoresTheSwitch ? "didn't accept" : "isn't available right now") == true)
        }
    }

    @Test func aRefusedListeningModeReturnsToTheSameRoom() {
        let bench = Bench.ready()
        #expect(bench.result { bench.controller.setListeningMode(.backgroundMusic, room: .livingRoom, completion: $0) } == true)
        bench.headset.replies[Message(.cinemaAvailable)] = bytes("E3 04 01")
        #expect(bench.result { bench.controller.setListeningMode(.cinema, completion: $0) } == false)
        #expect(bench.controller.shown.listeningMode == .backgroundMusic && bench.controller.shown.room == .livingRoom)
        bench.headset.replies[Message(.backgroundMusicAvailable(.withErrorCode))] = bytes("E3 09 01")
        #expect(bench.result { bench.controller.setListeningMode(.cinema, completion: $0) } == false)
        #expect(bench.controller.shown.listeningMode == .standard, "nothing is turned on against the headphones' answer")
        #expect(bench.headset.writes.last?.starts(with: [0xE8, 0x09, 0x01]) == true)
    }

    @Test(arguments: [0xA0, 0xA1, 0xA2] as [UInt8]) func aCurveStaysInItsOwnSlot(_ slot: UInt8) {
        let bench = Bench.ready()
        #expect(bench.result { bench.controller.setEqualizerPreset(slot, completion: $0) } == true)
        #expect(bench.result { bench.controller.setEqualizerCurve([3, 0, 0, 0, 0, 0, 0, 0, 0, 0], completion: $0) } == true)
        #expect(bench.headset.writes.last == bytes("58 00") + [slot] + bytes("0A 09 06 06 06 06 06 06 06 06 06"))
        #expect(bench.controller.shown.equalizer?.preset == slot && bench.controller.notice == nil)
    }

    @Test func editingAFixedPresetGoesToManual() {
        let bench = Bench.ready()
        #expect(bench.result { bench.controller.setEqualizerCurve([3, 0, 0, 0, 0, 0, 0, 0, 0, 0], completion: $0) } == true)
        #expect(bench.controller.shown.equalizer?.preset == EqualizerPreset.manual)
    }

    @Test func answersTheTouchPanelQuestionOnlyWhenTheConnectionStays() {
        for (caution, answer) in [("99 00 0A 01", "98 00 0A 01"), ("99 00 0B 01", "98 00 0B 00")] {
            let bench = Bench.ready()
            bench.headset.beforeWrite = { message in
                if message.body[0] == 0xD8 {
                    bench.headset.ignoresWrites = true
                    bench.headset.notify(.one, bytes(caution))
                }
                if message.body == bytes("98 00 0A 01") { bench.headset.replies[Message(.generalSetting(0xD3))] = bytes("D7 D3 00 01") }
            }
            let accepts = answer.hasSuffix("01")
            #expect(bench.result { bench.controller.setTouchPanel(false, completion: $0) } == accepts)
            #expect(bench.headset.writes == [bytes("94 00 00"), bytes("D8 D3 00 01"), bytes(answer), bytes("94 00 01")])
            #expect(bench.controller.shown.touchPanel == !accepts && (bench.controller.notice?.contains("have to disconnect") == true) == !accepts)
        }
    }

    @Test func switchesTheDevice() {
        let bench = Bench()
        bench.headset.replies[Message(.devices(.withClass))] = Sample.devices([("MacBook", 1), ("iPhone", 2)], playing: 1)
        bench.connect()
        bench.headset.beforeWrite = { message in
            if message.table == .two, message.body[0] == 0x3C { bench.headset.replies[Message(.devices(.withClass))] = Sample.devices([("MacBook", 1), ("iPhone", 2)], playing: 2) }
        }
        let phone = bench.controller.shown.devices![1]
        #expect(bench.result { bench.controller.play(from: phone, completion: $0) } == true && bench.controller.shown.devices?.map(\.isPlaying) == [false, true])
    }

    @Test func changesNothingBeforeItIsConnected() {
        let bench = Bench()
        var worked: Bool?
        bench.controller.setDSEE(true) { worked = $0 }
        #expect(worked == false)
        bench.connect()
        #expect(bench.headset.writes.isEmpty)
    }
}
