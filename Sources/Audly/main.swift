import AppKit

MainActor.assumeIsolated {
    if let running = RunningCopy.find() { return running.showPanel() }
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
