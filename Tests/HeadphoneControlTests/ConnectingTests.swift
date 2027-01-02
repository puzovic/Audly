import HeadphoneLink
import SimulatedHeadphones
import Testing
@testable import HeadphoneControl

@MainActor
@Suite struct Connecting {
    @Test func readsEverythingAndChangesNothing() {
        let bench = Bench()
        bench.connect()
        #expect(bench.controller.phase == .ready && bench.phases == [.connecting, .ready])
        #expect(bench.controller.shown.battery?.percent == 89 && bench.controller.shown.touchPanel == true && bench.controller.shown.sidetone == true)
        #expect(bench.controller.shown.devices?.count == 2 && bench.controller.notice == nil)
        #expect(bench.memory.model?.name == "WH-1000XM6" && bench.memory.finish == .silver)
        bench.schedule.advance(20)
        #expect(bench.headset.writes.isEmpty)
        #expect(Set(bench.headset.received.map(\.message)).count == bench.headset.received.count, "nothing is asked twice")
    }

    @Test(arguments: [Sample.xm5, .earbuds, .simple]) func readsOtherModels(_ sample: Sample) {
        let bench = Bench.ready(sample)
        #expect(bench.controller.phase == .ready && bench.controller.shown.noiseControl != nil && bench.controller.shown.equalizer != nil)
        #expect(bench.headset.writes.isEmpty)
    }

    @Test func reconnectsWhenHeadphonesComeBackOn() {
        let bench = Bench.ready()
        bench.device.turnOff()
        bench.schedule.advance(5)
        #expect(bench.controller.phase == .notConnected)
        bench.device.isOn = true
        #expect(bench.waitUntilReady(5))
        #expect(bench.phases == [.connecting, .ready, .connecting, .notConnected, .connecting, .ready])
    }

    @Test func reconnectsAfterAShortBreak() {
        let bench = Bench.ready()
        bench.device.drop()
        #expect(bench.controller.phase == .connecting && bench.waitUntilReady(5))
        bench.headset.isDead = true
        bench.controller.setDSEE(true)
        bench.schedule.advance(upTo: 5) { bench.controller.phase == .connecting }
        bench.headset.isDead = false
        #expect(bench.waitUntilReady(10), "also when the headphones went silent")
        #expect(bench.controller.notice == nil)
    }

    @Test func stopsReconnectingWhenTheConnectionKeepsBreaking() {
        let bench = Bench.ready()
        for _ in 0..<3 {
            bench.device.drop()
            #expect(bench.waitUntilReady(5))
        }
        bench.device.drop()
        #expect(bench.controller.phase == .failed("The connection to the headphones closed."))
        let opened = bench.device.opened
        bench.schedule.advance(60)
        #expect(bench.device.opened == opened)
        bench.controller.connect()
        #expect(bench.waitUntilReady(5), "Try again starts over")
    }

    @Test func explainsARefusedConnectionAndRecovers() {
        let bench = Bench()
        bench.device.refusesConnections = true
        bench.controller.panelOpened()
        bench.schedule.advance(5)
        guard case .failed(let message) = bench.controller.phase else { return #expect(Bool(false), "\(bench.controller.phase)") }
        #expect(message.contains("one controller at a time") && bench.device.opened == 3)
        bench.schedule.advance(30)
        #expect(bench.phases == [.connecting, .failed(message)], "the panel stays still")

        bench.device.refusesConnections = false
        bench.controller.connect()
        #expect(bench.waitUntilReady(5) && bench.device.refreshes == 1, "the services are read afresh before the next try")

        bench.device.refusesConnections = true
        bench.device.drop()
        bench.schedule.advance(10)
        bench.device.isOn = false
        bench.schedule.advance(4)
        #expect(bench.controller.phase == .notConnected)
        bench.device.isOn = true
        bench.device.refusesConnections = false
        #expect(bench.waitUntilReady(10), "turning them off and on also helps")
    }

    @Test func staysStillWhileOnlyAnotherBrandIsConnected() {
        let bench = Bench()
        let other = bench.otherDevice("Other")
        bench.bluetooth.devices = [other]
        bench.controller.panelOpened()
        bench.schedule.advance(60)
        #expect(bench.phases == [.connecting, .notConnected])
        #expect((2...6).contains(other.refreshes))
        bench.bluetooth.devices.append(bench.device)
        #expect(bench.waitUntilReady(5), "and still notices the headphones")
    }

    @Test func findsHeadphonesWhoseServicesTheMacDoesNotKnowYet() {
        let bench = Bench()
        bench.device.service = .none
        bench.device.serviceAfterRefresh = .current
        bench.controller.panelOpened()
        #expect(bench.waitUntilReady(5) && bench.device.refreshes == 1)
    }

    @Test func triesTheNextDeviceWhenOneIsNotSupported() {
        let bench = Bench()
        let speaker = bench.otherDevice("Speaker", service: .current)
        speaker.headset.replies[Message(.model)] = Sample.text("05 01", "SRS-XB100")
        bench.bluetooth.devices = [speaker, bench.device]
        bench.connect()
        #expect(bench.controller.phase == .ready && bench.controller.model?.name == "WH-1000XM6")

        let alone = Bench()
        alone.headset.replies[Message(.model)] = Sample.text("05 01", "SRS-XB100")
        alone.controller.panelOpened()
        alone.schedule.advance(20)
        #expect(alone.controller.phase == .failed("Audly is made for Sony headphones and earbuds, and doesn't know the SRS-XB100."))
        #expect(alone.memory.model == nil && alone.device.opened == 1)
    }

    @Test func leavesOlderModelsAlone() {
        let bench = Bench()
        let old = bench.otherDevice("WH-1000XM4", service: .older)
        bench.bluetooth.devices = [old]
        bench.controller.panelOpened()
        bench.schedule.advance(20)
        #expect(bench.controller.phase == .failed("The WH-1000XM4 uses Sony's older protocol, which Audly doesn't support.") && old.opened == 0)

        bench.bluetooth.devices = [bench.device]
        bench.headset.replies[Message(.hello)] = bytes("01 00 01 00")
        bench.schedule.advance(10)
        #expect(bench.controller.phase == .failed("This model uses Sony's older protocol, which Audly doesn't support."))
        #expect(bench.headset.received.map(\.message) == [Message(.hello)], "nothing but the greeting")
    }

    @Test func doesNotCallSilentHeadphonesOld() {
        let bench = Bench()
        bench.headset.silent = [Message(.hello)]
        bench.controller.panelOpened()
        bench.schedule.advance(10)
        #expect(bench.controller.phase == .failed("The headphones didn't answer. Turn them off and on again."))
        bench.headset.silent = []
        bench.controller.connect()
        #expect(bench.waitUntilReady(5))
    }

    @Test(arguments: [Command.hello, .model, .functions, .functionsTableTwo]) func asksAgainWhenAnImportantAnswerIsLost(_ command: Command) {
        let bench = Bench()
        bench.headset.silentOnce = [Message(command)]
        bench.connect()
        #expect(bench.controller.phase == .ready && bench.controller.shown.battery != nil && bench.controller.shown.voiceGuidance == true)
        #expect(bench.controller.notice == nil && bench.headset.count(command) == 2)
    }

    @Test func saysSoWhenTheHeadphonesDoNotReportWhatTheyCanDo() {
        let bench = Bench()
        bench.headset.silent = [Message(.functions)]
        bench.controller.panelOpened()
        bench.schedule.advance(10)
        #expect(bench.controller.phase == .failed("The headphones didn't say what they can do."))
    }

    @Test func fillsInAControlThatWasNotReported() {
        let noise = Command.noiseControl(.adaptive)
        let bench = Bench()
        bench.headset.silentOnce = [Message(noise)]
        bench.connect()
        #expect(bench.controller.shown.noiseControl == nil)
        bench.schedule.advance(2)
        #expect(bench.controller.shown.noiseControl != nil && bench.controller.notice == nil)

        let silent = Bench()
        silent.headset.silent = [Message(noise)]
        silent.connect()
        silent.schedule.advance(5)
        #expect(silent.controller.phase == .ready && silent.controller.notice?.contains("some controls are missing") == true)
        silent.headset.silent = []
        silent.controller.panelClosed()
        silent.controller.panelOpened()
        silent.schedule.advance(1)
        #expect(silent.controller.shown.noiseControl != nil && silent.controller.notice == nil)
    }

    @Test func staysQuietAboutAnswersThatHideNothing() {
        let bench = Bench()
        bench.headset.silent = [Message(.equalizerBands), Message(.autoOffChoices(.wearing))]
        bench.connect()
        bench.schedule.advance(10)
        #expect(bench.controller.phase == .ready && bench.controller.notice == nil && !bench.controller.shown.equalizerLabels.isEmpty)
    }

    @Test func closingWhileReadingStopsEverything() {
        let bench = Bench()
        bench.controller.panelOpened()
        bench.schedule.advance(upTo: 5) { bench.headset.received.count > 12 }
        bench.controller.disconnect()
        let asked = bench.headset.received.count
        bench.schedule.advance(1)
        #expect(bench.headset.received.count == asked && bench.phases == [.connecting, .idle])
        bench.connect()
        #expect(bench.phases == [.connecting, .idle, .connecting, .ready])
    }

    @Test func releasesTheHeadphonesAWhileAfterThePanelCloses() {
        let bench = Bench.ready()
        bench.controller.panelClosed()
        bench.schedule.advance(29)
        #expect(bench.controller.phase == .ready)
        bench.controller.panelOpened()
        bench.schedule.advance(40)
        #expect(bench.controller.phase == .ready, "reopening keeps them")
        bench.controller.panelClosed()
        bench.schedule.advance(31)
        #expect(bench.controller.phase == .idle)
        bench.schedule.advance(120)
        #expect(bench.device.opened == 1)
    }

    @Test func asksForBluetoothAccess() {
        let bench = Bench()
        bench.bluetooth.access = .undecided
        bench.controller.panelOpened()
        bench.schedule.advance(20)
        #expect(bench.controller.phase == .connecting && bench.device.opened == 0)
        bench.bluetooth.answerAccess(.allowed)
        #expect(bench.waitUntilReady(5))

        let late = Bench()
        late.bluetooth.access = .undecided
        late.controller.panelOpened()
        late.controller.panelClosed()
        late.schedule.advance(31)
        late.bluetooth.answerAccess(.allowed)
        late.schedule.advance(20)
        #expect(late.controller.phase == .idle && late.device.opened == 0, "a late yes doesn't connect behind a closed panel")

        let refused = Bench()
        refused.bluetooth.access = .undecided
        refused.controller.panelOpened()
        refused.bluetooth.answerAccess(.denied)
        #expect(refused.controller.phase == .permissionNeeded)
        refused.bluetooth.access = .allowed
        #expect(refused.waitUntilReady(10), "allowed later in System Settings")
    }
}
