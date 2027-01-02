import AppKit

MainActor.assumeIsolated {
    let arguments = Array(CommandLine.arguments.dropFirst())
    guard arguments.count == 2, let mode = Mode(rawValue: arguments[0]) else {
        print("Usage: one of \(Mode.allCases.map(\.rawValue).joined(separator: ", ")), then a file, or a folder for the pictures.")
        exit(64)
    }
    let app = NSApplication.shared
    let delegate = CheckDelegate(mode: mode, path: URL(fileURLWithPath: arguments[1]))
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
