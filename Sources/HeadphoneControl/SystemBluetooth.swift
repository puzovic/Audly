import CoreBluetooth
import Foundation
import IOBluetooth

package final class SystemBluetooth: NSObject, Bluetooth {
    private var central: CBCentralManager?
    private var onAnswer: (@MainActor () -> Void)?

    package var access: BluetoothAccess {
        switch CBManager.authorization {
        case .allowedAlways: return .allowed
        case .notDetermined: return .undecided
        default: return .denied
        }
    }

    package var isClosing: Bool { SystemChannel.isClosing }

    package func askForAccess(then: @escaping @MainActor () -> Void) {
        onAnswer = then
        central = CBCentralManager(delegate: self, queue: .main)
    }

    package func connectedDevices() -> [HeadphoneDevice] {
        ((IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? [])
            .filter { $0.isConnected() && $0.deviceClassMajor == BluetoothDeviceClassMajor(kBluetoothDeviceClassMajorAudio) }
            .map(SystemDevice.init)
    }
}

extension SystemBluetooth: CBCentralManagerDelegate {
    package nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        MainActor.assumeIsolated {
            guard access != .undecided, let onAnswer else { return }
            self.onAnswer = nil
            self.central = nil
            onAnswer()
        }
    }
}

private struct SystemDevice: HeadphoneDevice {
    let device: IOBluetoothDevice

    private static let current = IOBluetoothSDPUUID(uuid: "956C7B26-D49A-4BA8-B03F-B17D393CB6E2")
    private static let older = IOBluetoothSDPUUID(uuid: "96CC203E-5068-46AD-B32D-E316F5E069BA")

    var id: String { device.addressString ?? "" }
    var name: String? { device.name }

    var service: HeadphoneService {
        if channelID != nil { return .current }
        return device.getServiceRecord(for: Self.older) == nil ? .none : .older
    }

    private var channelID: BluetoothRFCOMMChannelID? {
        var id: BluetoothRFCOMMChannelID = 0
        guard let record = device.getServiceRecord(for: Self.current), record.getRFCOMMChannelID(&id) == kIOReturnSuccess, id > 0 else { return nil }
        return id
    }

    func refreshServices() { device.performSDPQuery(nil) }
    func makeChannel() -> Channel { SystemChannel(device, channelID ?? 0) }
}

private extension IOBluetoothSDPUUID {
    convenience init(uuid: String) {
        let bytes = withUnsafeBytes(of: UUID(uuidString: uuid)!.uuid) { Array($0) }
        self.init(bytes: bytes, length: bytes.count)
    }
}

private final class SystemChannel: NSObject, Channel {
    var onOpen: (String?) -> Void = { _ in }
    var onData: ([UInt8]) -> Void = { _ in }
    var onClosed: () -> Void = {}

    private static let openTimeout = 3.0
    private static let closeTimeout = 20.0
    private static var closing: [SystemChannel] = []
    static var isClosing: Bool { !closing.isEmpty }

    private let device: IOBluetoothDevice
    private let id: BluetoothRFCOMMChannelID
    private var channel: IOBluetoothRFCOMMChannel?
    private var isOpening = false
    private var isClosed = false

    init(_ device: IOBluetoothDevice, _ id: BluetoothRFCOMMChannelID) {
        self.device = device
        self.id = id
    }

    func open() {
        isOpening = true
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.openTimeout) { [weak self] in
            MainActor.assumeIsolated { self?.finishOpening(kIOReturnTimeout) }
        }
        var handle: IOBluetoothRFCOMMChannel?
        let result = device.openRFCOMMChannelAsync(&handle, withChannelID: id, delegate: self)
        channel = handle
        if result != kIOReturnSuccess {
            finishOpening(result)
        } else if handle == nil {
            finishOpening(kIOReturnError)
        }
    }

    func write(_ bytes: [UInt8]) {
        guard !isClosed, let channel else { return }
        let copy = UnsafeMutablePointer<UInt8>.allocate(capacity: bytes.count)
        copy.initialize(from: bytes, count: bytes.count)
        if channel.writeAsync(copy, length: UInt16(bytes.count), refcon: copy) != kIOReturnSuccess { copy.deallocate() }
    }

    func close() {
        guard !isClosed else { return }
        isClosed = true
        isOpening = false
        guard let channel else { return }
        Self.closing.append(self)
        channel.close()
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.closeTimeout) { MainActor.assumeIsolated { self.release() } }
    }

    private func release() {
        channel?.setDelegate(nil)
        channel = nil
        Self.closing.removeAll { $0 === self }
    }

    private func finishOpening(_ status: IOReturn) {
        guard isOpening else { return }
        isOpening = false
        guard status != kIOReturnSuccess else { return onOpen(nil) }
        close()
        onOpen(String(format: "0x%08X", UInt32(bitPattern: status)))
    }
}

extension SystemChannel: IOBluetoothRFCOMMChannelDelegate {
    nonisolated func rfcommChannelOpenComplete(_ channel: IOBluetoothRFCOMMChannel!, status error: IOReturn) {
        MainActor.assumeIsolated {
            if isClosed { channel?.close() } else { finishOpening(error) }
        }
    }

    nonisolated func rfcommChannelData(_ channel: IOBluetoothRFCOMMChannel!, data: UnsafeMutableRawPointer!, length: Int) {
        guard let data else { return }
        let bytes = Array(UnsafeRawBufferPointer(start: data, count: length))
        MainActor.assumeIsolated { if !isClosed { onData(bytes) } }
    }

    nonisolated func rfcommChannelWriteComplete(_ channel: IOBluetoothRFCOMMChannel!, refcon: UnsafeMutableRawPointer!, status error: IOReturn) {
        refcon?.assumingMemoryBound(to: UInt8.self).deallocate()
    }

    nonisolated func rfcommChannelClosed(_ channel: IOBluetoothRFCOMMChannel!) {
        MainActor.assumeIsolated {
            if isClosed { return release() }
            isClosed = true
            if isOpening { finishOpening(kIOReturnNotOpen) } else { onClosed() }
        }
    }
}
