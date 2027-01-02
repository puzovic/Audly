import HeadphoneLink
import SimulatedHeadphones
import Testing
@testable import HeadphoneControl

@MainActor
@Suite struct FollowingLoudness {
    private let loudness = Command.loudness(2)

    @Test func asksOnlyWhileItIsShown() {
        let bench = Bench.ready()
        bench.schedule.advance(30)
        #expect(bench.headset.count(loudness) == 1, "read once when connecting")
        bench.controller.followsLoudness = true
        bench.headset.replies[Message(loudness)] = bytes("5B 02 44 03")
        bench.schedule.advance(9)
        #expect(bench.headset.count(loudness) == 6 && bench.controller.shown.loudness == .decibels(68))
        bench.controller.followsLoudness = false
        bench.schedule.advance(30)
        #expect(bench.headset.count(loudness) == 6)
    }

    @Test func goesOnAfterAMissedAnswer() {
        let bench = Bench.ready()
        bench.controller.followsLoudness = true
        bench.schedule.advance(5)
        bench.headset.silentOnce = [Message(loudness)]
        bench.schedule.advance(5)
        let asked = bench.headset.count(loudness)
        bench.schedule.advance(10)
        #expect(bench.headset.count(loudness) >= asked + 4)
    }

    @Test func asksLessOftenWhenNobodyAnswers() {
        let bench = Bench.ready()
        bench.headset.silent = [Message(loudness)]
        bench.controller.followsLoudness = true
        bench.schedule.advance(120)
        #expect((5...9).contains(bench.headset.count(loudness)) && bench.controller.phase == .ready)
    }

    @Test func keepsOneLoopAfterQuickReopening() {
        let bench = Bench.ready()
        for _ in 0..<5 {
            bench.controller.followsLoudness = false
            bench.controller.followsLoudness = true
            bench.schedule.advance(0.001)
        }
        bench.schedule.advance(1)
        let asked = bench.headset.count(loudness)
        bench.schedule.advance(10)
        #expect((4...5).contains(bench.headset.count(loudness) - asked))
    }

    @Test(arguments: [("5B 02 00 03", 7.0), ("5B 02 43 03", 17.0)]) func noticesThatItIsOff(reading: String, unsure: Double) {
        let bench = Bench.ready()
        bench.headset.replies[Message(loudness)] = bytes(reading)
        bench.controller.followsLoudness = true
        bench.schedule.advance(unsure)
        #expect(bench.controller.shown.measuresLoudness == nil)
        bench.schedule.advance(3)
        #expect(bench.controller.shown.measuresLoudness == false)
        #expect(bench.result { bench.controller.setMeasuresLoudness(true, completion: $0) } == true && bench.controller.shown.measuresLoudness == true)
        bench.schedule.advance(30)
        #expect(bench.controller.shown.measuresLoudness == true)
    }

    @Test func doesNotCallASilentMomentOff() {
        let bench = Bench.ready()
        bench.controller.followsLoudness = true
        bench.headset.replies[Message(loudness)] = bytes("5B 02 00 03")
        bench.schedule.advance(3)
        #expect(bench.controller.shown.measuresLoudness == nil)
        bench.headset.replies[Message(loudness)] = bytes("5B 02 38 03")
        bench.schedule.advance(3)
        #expect(bench.controller.shown.measuresLoudness == true)
        #expect(bench.result { bench.controller.setMeasuresLoudness(false, completion: $0) } == true && bench.controller.shown.measuresLoudness == false)
    }
}
