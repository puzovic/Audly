import AppUpdate
import Combine
import HeadphoneControl
import HeadphoneLink
import SwiftUI

package final class PanelPage: ObservableObject {
    @Published package var showsSettings = false
    @Published package var availableHeight = CGFloat.infinity
    @Published private(set) var isOpen = false
    private var observers: [NSObjectProtocol] = []

    package init() {
        for (name, open) in [(NSPopover.willShowNotification, true), (NSPopover.didCloseNotification, false)] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in self?.isOpen = open })
        }
    }

    package var showsLoudness: AnyPublisher<Bool, Never> {
        $showsSettings.combineLatest($isOpen).map { $0 && $1 }.removeDuplicates().eraseToAnyPublisher()
    }

    deinit { observers.forEach(NotificationCenter.default.removeObserver) }
}

package struct PanelView: View {
    @ObservedObject private var controller: Controller
    @ObservedObject private var page: PanelPage
    private let updater: Updater?

    package static let width: CGFloat = 340

    package init(controller: Controller, page: PanelPage, updater: Updater? = nil) {
        self.controller = controller
        self.page = page
        self.updater = updater
    }

    private var showsSettings: Bool { controller.phase == .ready && page.showsSettings }

    package var body: some View {
        PanelLayout(limit: page.availableHeight) {
            if !showsSettings {
                HeroView(phase: controller.phase, state: controller.shown, model: controller.model, finish: controller.finish, isOpen: page.isOpen)
            }
            ScrollView { content }
                .scrollBounceBehavior(.basedOnSize)
                .id(showsSettings)
                .layoutValue(key: Shrinks.self, value: true)
            footer
        }
        .frame(width: Self.width)
    }

    @ViewBuilder private var content: some View {
        switch controller.phase {
        case .ready:
            if page.showsSettings {
                SettingsView(controller: controller, state: controller.shown) { page.showsSettings = false }
            } else {
                ControlsView(controller: controller, state: controller.shown) { page.showsSettings = true }
            }
        case .idle, .connecting: EmptyView()
        case .notConnected:
            MessageView(title: "Headphones not connected",
                        detail: "Turn them on and connect them to this Mac. This panel updates by itself.")
        case .permissionNeeded:
            MessageView(title: "Bluetooth access is off",
                        detail: "Allow Audly in System Settings, under Privacy & Security > Bluetooth.",
                        button: "Open System Settings") {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth")!)
            }
        case .failed(let message):
            MessageView(title: "Not connected", detail: message, button: "Try again") { controller.connect() }
        }
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Divider()
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    if let note = controller.notice ?? firmwareNote { Text(note).fixedSize(horizontal: false, vertical: true) }
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(Self.version).foregroundStyle(.tertiary).layoutPriority(1)
                        if let updater { UpdateView(updater: updater) }
                    }
                    .font(.caption)
                }
                .foregroundStyle(.secondary)
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }.buttonStyle(.borderless)
            }
            .font(.callout)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
    }

    private static let version = "Audly \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")"

    private var firmwareNote: String? {
        guard controller.phase == .ready, controller.model?.support == .tested,
              let firmware = controller.shown.firmware, firmware != Controller.testedFirmware else { return nil }
        return "Only tested with firmware \(Controller.testedFirmware)"
    }
}

private struct Shrinks: LayoutValueKey { static let defaultValue = false }

private struct PanelLayout: Layout {
    let limit: CGFloat

    private func heights(_ parts: Subviews) -> [CGFloat] {
        var heights = parts.map { $0.sizeThatFits(ProposedViewSize(width: PanelView.width, height: nil)).height }
        let extra = heights.reduce(0, +) - limit
        if extra > 0, let part = parts.firstIndex(where: { $0[Shrinks.self] }) { heights[part] = max(heights[part] - extra, 0) }
        return heights
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: PanelView.width, height: heights(subviews).reduce(0, +))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for (part, height) in zip(subviews, heights(subviews)) {
            part.place(at: CGPoint(x: bounds.minX, y: y), proposal: ProposedViewSize(width: PanelView.width, height: height))
            y += height
        }
    }
}

private struct MessageView: View {
    let title: String
    var detail: String?
    var button: String?
    var action: () -> Void = {}

    var body: some View {
        VStack(spacing: 10) {
            Text(title).font(.headline)
            if let detail {
                Text(detail).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let button { Button(button, action: action) }
        }
        .frame(maxWidth: .infinity)
        .padding(24)
    }
}

private struct ControlsView: View {
    let controller: Controller
    let state: HeadphoneState
    let showSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let noise = state.noiseControl {
                NoiseView(value: noise, kind: state.noiseKind ?? .standard, change: { controller.setNoiseControl($0) })
                Divider()
            }
            sound
            if let devices = state.devices, !devices.isEmpty {
                Divider()
                DevicesView(devices: devices, canSwitch: state.supportsDeviceSwitching) { controller.play(from: $0) }
            }
            if SettingsView.hasSettings(state) {
                Divider()
                Button(action: showSettings) {
                    HStack {
                        Text("More settings")
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
    }

    @ViewBuilder private var sound: some View {
        if let mode = state.listeningMode {
            Row("Listening mode") {
                Picker("Listening mode", selection: Binding(get: { mode }, set: { controller.setListeningMode($0) })) {
                    Text("Standard").tag(ListeningMode.standard)
                    if state.backgroundMusicKind != nil { Text("Background Music").tag(ListeningMode.backgroundMusic) }
                    if state.supportsCinema { Text("Cinema").tag(ListeningMode.cinema) }
                }
            }
            if mode == .backgroundMusic {
                Row("Room") {
                    Picker("Room", selection: Binding(get: { state.room }, set: { controller.setListeningMode(.backgroundMusic, room: $0) })) {
                        Text("My Room").tag(Room.myRoom)
                        Text("Living Room").tag(Room.livingRoom)
                        Text("Cafe").tag(Room.cafe)
                    }
                }
            }
        }
        if let layout = state.equalizerLayout, let equalizer = state.equalizer {
            let available = state.equalizerAvailable != false
            VStack(alignment: .leading, spacing: 10) {
                Row("Equalizer") {
                    Picker("Equalizer", selection: Binding(get: { equalizer.preset }, set: { controller.setEqualizerPreset($0) })) {
                        ForEach(layout.presets) { Text($0.name).tag($0.id) }
                    }
                }
                EqualizerView(decibels: equalizer.decibels, limit: layout.limit, labels: state.equalizerLabels) { controller.setEqualizerCurve($0) }
                    .disabled(layout.slotForCurve(selected: equalizer.preset) == nil)
            }
            .disabled(!available)
            .compositingGroup()
            .opacity(available ? 1 : 0.5)
            if !available {
                Text(state.listeningMode ?? .standard == .standard
                    ? "The headphones say the equalizer isn't available right now."
                    : "The equalizer works only in the Standard listening mode.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        if let dsee = state.dsee {
            SwitchRow(state.dseeName ?? "DSEE", detail: "Restores detail lost in compressed music. Uses more battery.", isOn: dsee) { controller.setDSEE($0) }
                .disabled(state.dseeAvailable == false)
        }
    }
}

private struct SettingsView: View {
    let controller: Controller
    let state: HeadphoneState
    let goBack: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button(action: goBack) {
                Label("More settings", systemImage: "chevron.left").font(.headline).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back")
            if let loudness = state.loudness {
                Divider()
                if let on = state.measuresLoudness {
                    SwitchRow("Measure loudness", detail: "Sony's Safe Listening. The headphones record how loud you listen.", isOn: on) {
                        controller.setMeasuresLoudness($0)
                    }
                }
                if state.measuresLoudness != false {
                    Row("Loudness now") { Text(Self.text(loudness)).monospacedDigit().foregroundStyle(.secondary) }
                }
            }
            if Self.hasWearing(state) { Divider(); wearing }
            if Self.hasControls(state) { Divider(); controls }
            if state.speakToChat != nil { Divider(); speakToChat }
            if Self.hasVoice(state) { Divider(); voice }
        }
        .padding(16)
    }

    static func hasSettings(_ s: HeadphoneState) -> Bool {
        s.loudness != nil || s.speakToChat != nil || hasWearing(s) || hasControls(s) || hasVoice(s)
    }
    private static func hasWearing(_ s: HeadphoneState) -> Bool { s.autoPause != nil || s.autoOff != nil }
    private static func hasControls(_ s: HeadphoneState) -> Bool { s.touchPanel != nil || s.headGestures != nil || s.noiseButton != nil }
    private static func hasVoice(_ s: HeadphoneState) -> Bool { s.sidetone != nil || s.voiceGuidance != nil }

    @ViewBuilder private var wearing: some View {
        if let on = state.autoPause {
            SwitchRow("Pause when taken off", detail: "Music resumes when you put them back on.", isOn: on) { controller.setAutoPause($0) }
        }
        if let autoOff = state.autoOff {
            if state.autoOffKind == .timer {
                Row("Turn off when not in use") {
                    Picker("Turn off when not in use", selection: Binding(get: { autoOff.current }, set: { controller.setAutoOff(autoOff.choosing($0)) })) {
                        ForEach(Self.timers.filter { state.autoOffChoices.contains($0.0) || $0.0 == autoOff.current }, id: \.0) { Text($0.1).tag($0.0) }
                    }
                }
            } else {
                SwitchRow("Turn off when taken off", isOn: autoOff.current != .never) {
                    controller.setAutoOff(autoOff.choosing($0 ? .whenTakenOff : .never))
                }
            }
        }
    }

    private static let timers: [(AutoOff.Choice, String)] = [
        (.fiveMinutes, "After 5 minutes"), (.fifteenMinutes, "After 15 minutes"), (.thirtyMinutes, "After 30 minutes"),
        (.oneHour, "After 1 hour"), (.threeHours, "After 3 hours"), (.never, "Never"),
    ]

    @ViewBuilder private var controls: some View {
        if let on = state.touchPanel {
            SwitchRow("Touch panel", detail: "Tapping and swiping on the right ear cup.", isOn: on) { controller.setTouchPanel($0) }
        }
        if let on = state.headGestures {
            SwitchRow("Head gestures", detail: "Nod to answer a call, shake your head to decline.", isOn: on) { controller.setHeadGestures($0) }
        }
        if let button = state.noiseButton {
            Row("Noise button") {
                Picker("Noise button", selection: Binding(get: { button }, set: { controller.setNoiseButton($0) })) {
                    Text("Cancelling, Ambient").tag(NoiseButton.cancellingAmbient)
                    Text("Cancelling, Ambient, Off").tag(NoiseButton.cancellingAmbientOff)
                    Text("Cancelling, Off").tag(NoiseButton.cancellingOff)
                    Text("Ambient, Off").tag(NoiseButton.ambientOff)
                }
            }
        }
    }

    @ViewBuilder private var speakToChat: some View {
        if let speak = state.speakToChat {
            SwitchRow("Speak-to-Chat", detail: "Pauses music when you start talking.", isOn: speak) { controller.setSpeakToChat($0) }
            if speak, let details = state.speakToChatDetails {
                Row("Voice detection") {
                    Picker("Voice detection", selection: Binding(get: { details.sensitivity }, set: {
                        controller.setSpeakToChatDetails(.init(sensitivity: $0, duration: details.duration))
                    })) {
                        Text("Automatic").tag(SpeakToChatDetails.Sensitivity.automatic)
                        Text("High").tag(SpeakToChatDetails.Sensitivity.high)
                        Text("Low").tag(SpeakToChatDetails.Sensitivity.low)
                    }
                }
                Row("Music resumes") {
                    Picker("Music resumes", selection: Binding(get: { details.duration }, set: {
                        controller.setSpeakToChatDetails(.init(sensitivity: details.sensitivity, duration: $0))
                    })) {
                        Text("After a short wait").tag(SpeakToChatDetails.Duration.short)
                        Text("After a normal wait").tag(SpeakToChatDetails.Duration.standard)
                        Text("After a long wait").tag(SpeakToChatDetails.Duration.long)
                        Text("Not by itself").tag(SpeakToChatDetails.Duration.untilTapped)
                    }
                }
            }
        }
    }

    @ViewBuilder private var voice: some View {
        if let on = state.sidetone {
            SwitchRow("Hear yourself in calls", isOn: on) { controller.setSidetone($0) }
        }
        if let on = state.voiceGuidance {
            SwitchRow("Voice guidance", detail: "Spoken messages from the headphones.", isOn: on) { controller.setVoiceGuidance($0) }
            if on, let volume = state.voiceGuidanceVolume {
                Row("Guidance volume") {
                    Picker("Guidance volume", selection: Binding(get: { volume }, set: { controller.setVoiceGuidanceVolume($0) })) {
                        Text("Highest").tag(2)
                        Text("High").tag(1)
                        Text("Medium").tag(0)
                        Text("Low").tag(-1)
                        Text("Lowest").tag(-2)
                    }
                }
            }
        }
    }

    private static func text(_ loudness: Loudness) -> String {
        switch loudness {
        case .decibels(let level): return "\(level) dB"
        case .notPlaying: return "Nothing playing"
        case .inCall: return "Not measured in calls"
        case .notWorn: return "Not being worn"
        case .notMeasured: return "No reading yet"
        }
    }
}

private struct Row<Control: View>: View {
    let title: String
    let control: Control

    init(_ title: String, @ViewBuilder control: () -> Control) {
        self.title = title
        self.control = control()
    }

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            control.labelsHidden().fixedSize()
        }
    }
}

private struct SwitchRow: View {
    let title: String
    let detail: String?
    let isOn: Bool
    let change: (Bool) -> Void

    init(_ title: String, detail: String? = nil, isOn: Bool, change: @escaping (Bool) -> Void) {
        self.title = title
        self.detail = detail
        self.isOn = isOn
        self.change = change
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                if let detail {
                    Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            Toggle(title, isOn: Binding(get: { isOn }, set: change)).labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
    }
}

private struct NoiseView: View {
    let value: NoiseControl
    let kind: NoiseControl.Kind
    let change: (NoiseControl) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Noise control", selection: Binding(get: { value.mode }, set: { mode in edit { $0.mode = mode } })) {
                if kind != .ambientOnly { Text("Noise Cancelling").tag(NoiseControl.Mode.noiseCancelling) }
                Text("Ambient").tag(NoiseControl.Mode.ambient)
                Text("Off").tag(NoiseControl.Mode.off)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            if value.mode == .ambient {
                if kind == .adaptive {
                    SwitchRow("Automatic level", detail: "Follows the noise around you.", isOn: value.autoAmbient) { on in edit { $0.autoAmbient = on } }
                }
                if value.autoAmbient {
                    Row("Sensitivity") {
                        Picker("Sensitivity", selection: Binding(get: { value.sensitivity }, set: { new in edit { $0.sensitivity = new } })) {
                            Text("High").tag(UInt8(1))
                            Text("Standard").tag(UInt8(0))
                            Text("Low").tag(UInt8(2))
                        }
                    }
                } else {
                    levelSlider
                }
                SwitchRow("Focus on voices", isOn: value.focusOnVoice) { on in edit { $0.focusOnVoice = on } }
            }
        }
    }

    private var levelSlider: some View {
        HStack {
            Text("Ambient level")
            Slider(value: Binding(get: { Double(value.level) }, set: { level in
                let level = Int(level.rounded())
                if level != value.level { edit { $0.level = level } }
            }), in: 1...20)
            .accessibilityLabel("Ambient level")
            Text("\(value.level)").monospacedDigit().frame(width: 20, alignment: .trailing)
        }
    }

    private func edit(_ body: (inout NoiseControl) -> Void) {
        var copy = value
        body(&copy)
        change(copy)
    }
}

private final class DraftCurve: ObservableObject {
    @Published var decibels: [Int]?
}

private struct EqualizerView: View {
    let decibels: [Int]
    let limit: Int
    let labels: [String]
    let commit: ([Int]) -> Void

    @StateObject private var draft = DraftCurve()

    var body: some View {
        let shown = draft.decibels ?? decibels
        HStack(spacing: 0) {
            ForEach(shown.indices, id: \.self) { band in
                BandView(value: shown[band], limit: limit, label: band < labels.count ? labels[band] : "\(band + 1)") { value, ended in
                    var copy = shown
                    copy[band] = value
                    draft.decibels = ended ? nil : copy
                    if ended, copy != decibels { commit(copy) }
                }
            }
        }
    }
}

private struct BandView: View {
    let value: Int
    let limit: Int
    let label: String
    let change: (_ value: Int, _ ended: Bool) -> Void

    private let height = 90.0
    private let knob = 13.0

    var body: some View {
        VStack(spacing: 5) {
            Text(value > 0 ? "+\(value)" : "\(value)").monospacedDigit().foregroundStyle(value == 0 ? .secondary : .primary)
            ZStack(alignment: .top) {
                Capsule().fill(.quaternary).frame(width: 3)
                Rectangle().fill(.tertiary).frame(width: 9, height: 1).offset(y: height / 2 - 0.5)
                Capsule().fill(Color.accentColor).frame(width: 3, height: abs(y(value) - y(0))).offset(y: min(y(value), y(0)))
                Circle().fill(Color.accentColor).frame(width: knob, height: knob).offset(y: y(value) - knob / 2)
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { change(level(at: $0.location.y), false) }
                .onEnded { change(level(at: $0.location.y), true) })
            Text(label).foregroundStyle(.secondary)
        }
        .font(.caption)
        .accessibilityElement()
        .accessibilityLabel(label == "Bass" ? label : "\(label) hertz")
        .accessibilityValue("\(value) decibels")
        .accessibilityAdjustableAction { change(min(max(value + ($0 == .increment ? 1 : -1), -limit), limit), true) }
    }

    private func y(_ value: Int) -> Double {
        knob / 2 + (height - knob) * Double(limit - value) / Double(2 * limit)
    }

    private func level(at y: Double) -> Int {
        let raw = Double(limit) - (y - knob / 2) / (height - knob) * Double(2 * limit)
        return min(max(Int(raw.rounded()), -limit), limit)
    }
}

private struct DevicesView: View {
    let devices: [PairedDevice]
    let canSwitch: Bool
    let play: (PairedDevice) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Devices").foregroundStyle(.secondary)
            ForEach(devices) { device in
                HStack {
                    Text(device.name).lineLimit(1)
                    Spacer()
                    if device.isPlaying {
                        Label("Active", systemImage: "speaker.wave.2.fill").foregroundStyle(.secondary)
                    } else if device.isConnected, canSwitch {
                        Button("Switch to this") { play(device) }.controlSize(.small)
                    } else {
                        Text(device.isConnected ? "Connected" : "Not connected").foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}
