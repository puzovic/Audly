import AppKit

struct RunningCopy {
    private let app: NSRunningApplication

    static func find() -> RunningCopy? {
        guard let id = Bundle.main.bundleIdentifier else { return nil }
        let own = NSRunningApplication.current
        return NSRunningApplication.runningApplications(withBundleIdentifier: id)
            .first { $0 != own && !$0.isTerminated && $0.started(before: own) }
            .map(RunningCopy.init)
    }

    func showPanel() {
        guard let url = app.bundleURL else { return }
        let done = DispatchSemaphore(value: 0)
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, _ in done.signal() }
        _ = done.wait(timeout: .now() + 3)
    }
}

private extension NSRunningApplication {
    func started(before other: NSRunningApplication) -> Bool {
        let (start, otherStart) = (launchDate ?? .distantPast, other.launchDate ?? .distantFuture)
        return start == otherStart ? processIdentifier < other.processIdentifier : start < otherStart
    }
}
