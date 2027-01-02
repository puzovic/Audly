import HeadphoneLink
import SimulatedHeadphones
@testable import HeadphoneControl

@MainActor
final class Bench {
    let schedule = SimulatedSchedule()
    let bluetooth = SimulatedBluetooth()
    let memory = SimulatedMemory()
    let headset: SimulatedHeadset
    let device: SimulatedDevice
    let controller: Controller
    private(set) var phases: [Controller.Phase] = []
    private var watching: Any?

    init(_ sample: Sample = .xm6) {
        headset = SimulatedHeadset(schedule: schedule, replies: sample.replies)
        device = SimulatedDevice("Headphones", headset: headset)
        bluetooth.devices = [device]
        controller = Controller(bluetooth: bluetooth, schedule: schedule, memory: memory)
        watching = controller.$phase.dropFirst().sink { [weak self] in self?.phases.append($0) }
    }

    static func ready(_ sample: Sample = .xm6) -> Bench {
        let bench = Bench(sample)
        bench.connect()
        bench.schedule.advance(2)
        return bench
    }

    func connect() {
        controller.panelOpened()
        waitUntilReady()
    }

    @discardableResult
    func waitUntilReady(_ seconds: Double = 30) -> Bool {
        schedule.advance(upTo: seconds) { controller.phase == .ready }
    }

    func otherDevice(_ name: String, service: HeadphoneService = .none, sample: Sample = .xm6) -> SimulatedDevice {
        SimulatedDevice(name, service: service, headset: SimulatedHeadset(schedule: schedule, replies: sample.replies))
    }

    func result(within seconds: Double = 10, of change: (@escaping (Bool) -> Void) -> Void) -> Bool? {
        var worked: Bool?
        change { worked = $0 }
        schedule.advance(upTo: seconds) { worked != nil }
        return worked
    }
}
