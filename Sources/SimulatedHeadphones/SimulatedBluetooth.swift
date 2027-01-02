import HeadphoneControl
import HeadphoneLink

package final class SimulatedMemory: Memory {
    package var model: Model?
    package var finish: Finish?
    package init() {}
}

package final class SimulatedBluetooth: Bluetooth {
    package var access = BluetoothAccess.allowed
    package var isClosing = false
    package var devices: [SimulatedDevice]
    private var questions: [@MainActor () -> Void] = []

    package init(_ devices: [SimulatedDevice] = []) { self.devices = devices }

    package func askForAccess(then: @escaping @MainActor () -> Void) { questions.append(then) }
    package func connectedDevices() -> [HeadphoneDevice] { devices.filter(\.isOn) }

    package func answerAccess(_ access: BluetoothAccess) {
        self.access = access
        let waiting = questions
        questions = []
        waiting.forEach { $0() }
    }
}

package final class SimulatedDevice: HeadphoneDevice {
    package let id: String
    package let name: String?
    package var service: HeadphoneService
    package var serviceAfterRefresh: HeadphoneService?
    package var isOn = true
    package var refusesConnections = false
    package private(set) var refreshes = 0
    package private(set) var opened = 0
    package let headset: SimulatedHeadset
    private weak var channel: SimulatedChannel?

    package init(_ name: String, service: HeadphoneService = .current, headset: SimulatedHeadset) {
        id = name
        self.name = name
        self.service = service
        self.headset = headset
    }

    package func refreshServices() {
        refreshes += 1
        if let serviceAfterRefresh { service = serviceAfterRefresh }
    }

    package func makeChannel() -> Channel {
        opened += 1
        let channel = SimulatedChannel(self)
        self.channel = channel
        return channel
    }

    package func turnOff() {
        isOn = false
        drop()
    }

    package func drop() { channel?.drop() }
}

final class SimulatedChannel: Channel {
    var onOpen: (String?) -> Void = { _ in }
    var onData: ([UInt8]) -> Void = { _ in }
    var onClosed: () -> Void = {}

    private let device: SimulatedDevice
    private var isClosed = false

    init(_ device: SimulatedDevice) { self.device = device }

    func open() {
        device.headset.schedule.after(0.05) { [weak self] in
            guard let self, !isClosed else { return }
            guard device.isOn, !device.refusesConnections else {
                isClosed = true
                return onOpen("refused")
            }
            device.headset.connect { [weak self] in self?.deliver($0) }
            onOpen(nil)
        }
    }

    func write(_ bytes: [UInt8]) { if !isClosed { device.headset.receive(bytes) } }
    func close() { isClosed = true }

    func drop() {
        guard !isClosed else { return }
        isClosed = true
        onClosed()
    }

    private func deliver(_ bytes: [UInt8]) { if !isClosed { onData(bytes) } }
}
