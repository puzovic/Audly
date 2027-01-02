package enum BluetoothAccess { case allowed, undecided, denied }
package enum HeadphoneService { case current, older, none }

@MainActor
package protocol Bluetooth: AnyObject {
    var access: BluetoothAccess { get }
    var isClosing: Bool { get }
    func askForAccess(then: @escaping @MainActor () -> Void)
    func connectedDevices() -> [HeadphoneDevice]
}

@MainActor
package protocol HeadphoneDevice {
    var id: String { get }
    var name: String? { get }
    var service: HeadphoneService { get }
    func refreshServices()
    func makeChannel() -> Channel
}

@MainActor
package protocol Channel: AnyObject {
    var onOpen: (_ failure: String?) -> Void { get set }
    var onData: ([UInt8]) -> Void { get set }
    var onClosed: () -> Void { get set }
    func open()
    func write(_ bytes: [UInt8])
    func close()
}
