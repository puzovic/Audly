import AppKit
import HeadphoneControl
import SimulatedHeadphones

@MainActor
final class CheckDelegate: NSObject, NSApplicationDelegate {
    private let mode: Mode
    private let path: URL
    private var checks: HeadphoneChecks?

    init(mode: Mode, path: URL) {
        self.mode = mode
        self.path = path
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let bluetooth: Bluetooth = mode.usesHeadphones ? SystemBluetooth() : SimulatedBluetooth()
        let controller = Controller(bluetooth: bluetooth, schedule: MainSchedule(), memory: SimulatedMemory())
        let report = Report(file: mode.usesHeadphones ? path : path.appendingPathComponent("result.txt"))
        switch mode {
        case .draw: Drawings(controller: controller, folder: path, report: report).run()
        case .animation: AnimationCheck(controller: controller, folder: path, report: report).run()
        default:
            guard !isAudlyRunning else { return report.finish("quit Audly first: the headphones accept one app at a time") }
            checks = HeadphoneChecks(mode: mode, controller: controller, report: report)
            checks?.run()
        }
    }

    private var isAudlyRunning: Bool {
        guard let id = Bundle.main.bundleIdentifier, id.hasSuffix(".check") else { return false }
        return !NSRunningApplication.runningApplications(withBundleIdentifier: String(id.dropLast(6))).isEmpty
    }
}
