enum Mode: String, CaseIterable {
    case report = "--report"
    case watchLoudness = "--watch-loudness"
    case reconnect = "--test-reconnect"
    case changes = "--test-changes"
    case settings = "--test-settings"
    case touchPanel = "--test-touch"
    case loudness = "--test-loudness"
    case devices = "--test-devices"
    case draw = "--draw"
    case animation = "--test-animation"

    var usesHeadphones: Bool { self != .draw && self != .animation }
}
