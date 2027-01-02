public struct Battery: Equatable, Sendable {
    public var percent: Int
    public var charging: Bool

    public init(percent: Int, charging: Bool) {
        self.percent = percent
        self.charging = charging
    }

    public enum Source: UInt8, CaseIterable, Sendable {
        case single = 0x00, earbuds = 0x01, chargingCase = 0x02
        case singleWithThreshold = 0x08, earbudsWithThreshold = 0x09, chargingCaseWithThreshold = 0x0A
    }
}

public struct NoiseControl: Equatable, Sendable {
    public enum Kind: UInt8, CaseIterable, Sendable {
        case standard = 0x17
        case adaptive = 0x19
        case ambientOnly = 0x22
    }
    public enum Mode: String, CaseIterable, Sendable { case noiseCancelling, ambient, off }
    public static let levels = 1...20

    public var mode: Mode
    public var level: Int
    public var focusOnVoice: Bool
    public var autoAmbient: Bool
    public var sensitivity: UInt8

    public init(mode: Mode, level: Int, focusOnVoice: Bool, autoAmbient: Bool = false, sensitivity: UInt8 = 0) {
        self.mode = mode
        self.level = level
        self.focusOnVoice = focusOnVoice
        self.autoAmbient = autoAmbient
        self.sensitivity = sensitivity
    }
}

public struct EqualizerPreset: Equatable, Sendable, Identifiable {
    public static let manual: UInt8 = 0xA0
    public static let ownCurves: ClosedRange<UInt8> = 0xA0...0xA3

    public var id: UInt8
    public var name: String

    static func name(for code: UInt8) -> String {
        let names: [UInt8: String] = [
            0x00: "Off", 0x10: "Bright", 0x11: "Excited", 0x12: "Mellow", 0x13: "Relaxed", 0x14: "Vocal",
            0x15: "Treble Boost", 0x16: "Bass Boost", 0x17: "Speech", 0x20: "Game", 0x30: "Heavy", 0x31: "Clear",
            0x32: "Hard", 0x33: "Soft", 0xA0: "Manual", 0xA1: "Custom 1", 0xA2: "Custom 2", 0xA3: "Custom 3",
        ]
        return names[code] ?? "Preset \(code)"
    }
}

public struct EqualizerLayout: Equatable, Sendable {
    public var bandCount: Int
    public var limit: Int
    public var presets: [EqualizerPreset]

    public func keepsCurve(in slot: UInt8) -> Bool {
        EqualizerPreset.ownCurves.contains(slot) && presets.contains { $0.id == slot }
    }

    public func slotForCurve(selected: UInt8) -> UInt8? {
        [selected, EqualizerPreset.manual].first(where: keepsCurve)
    }
}

extension EqualizerLayout {
    init?(reply b: [UInt8]) {
        guard b.count >= 5, b[0] == 0x51, b[2] > 0, b[3] >= 3, b[3] % 2 == 1 else { return nil }
        var presets: [EqualizerPreset] = []
        var i = 5
        for _ in 0..<Int(b[4]) {
            guard i + 1 < b.count, i + 2 + Int(b[i + 1]) <= b.count else { return nil }
            let name = String(decoding: b[(i + 2)..<(i + 2 + Int(b[i + 1]))], as: UTF8.self)
            presets.append(EqualizerPreset(id: b[i], name: name.isEmpty ? EqualizerPreset.name(for: b[i]) : name))
            i += 2 + Int(b[i + 1])
        }
        self.init(bandCount: Int(b[2]), limit: (Int(b[3]) - 1) / 2, presets: presets)
    }
}

public struct Equalizer: Equatable, Sendable {
    public var preset: UInt8
    public var decibels: [Int]

    public init(preset: UInt8, decibels: [Int]) {
        self.preset = preset
        self.decibels = decibels
    }
}

public enum BackgroundMusicKind: UInt8, Sendable { case basic = 0x03, withErrorCode = 0x09 }

public enum Room: UInt8, CaseIterable, Sendable {
    case myRoom = 0, livingRoom = 1, cafe = 2
}

public enum ListeningMode: String, CaseIterable, Sendable { case standard, backgroundMusic, cinema }

public struct AutoOff: Equatable, Sendable {
    public enum Kind: UInt8, CaseIterable, Sendable { case timer = 0x04, wearing = 0x05 }
    public enum Choice: UInt8, Sendable, CaseIterable {
        case fiveMinutes = 0x00, fifteenMinutes = 0x04, thirtyMinutes = 0x01, oneHour = 0x02, threeHours = 0x03
        case whenTakenOff = 0x10, never = 0x11

        var isTimer: Bool { rawValue < 0x10 }
    }

    public var current: Choice
    public var lastTimer: Choice

    public init(current: Choice, lastTimer: Choice) {
        self.current = current
        self.lastTimer = lastTimer
    }

    public func choosing(_ choice: Choice) -> AutoOff {
        AutoOff(current: choice, lastTimer: choice.isTimer ? choice : lastTimer)
    }
}

public struct SpeakToChatDetails: Equatable, Sendable {
    public enum Sensitivity: UInt8, CaseIterable, Sendable { case automatic = 0, high = 1, low = 2 }
    public enum Duration: UInt8, CaseIterable, Sendable { case short = 0, standard = 1, long = 2, untilTapped = 3 }

    public var sensitivity: Sensitivity
    public var duration: Duration

    public init(sensitivity: Sensitivity, duration: Duration) {
        self.sensitivity = sensitivity
        self.duration = duration
    }
}

public enum NoiseButton: UInt8, CaseIterable, Sendable {
    case cancellingAmbientOff = 1, cancellingAmbient = 2, cancellingOff = 3, ambientOff = 4
}

public enum GeneralSetting: String, CaseIterable, Sendable {
    case sidetone = "SIDETONE_SETTING", touchPanel = "TOUCH_PANEL_SETTING"

    public static let slots: ClosedRange<UInt8> = 0xD1...0xD4

    static func named(in b: [UInt8]) -> (slot: UInt8, setting: GeneralSetting)? {
        guard b.count >= 5, b[0] == 0xD1, slots.contains(b[1]), b[2] == 0, b.count >= 5 + Int(b[4]) else { return nil }
        return GeneralSetting(rawValue: String(decoding: b[5..<(5 + Int(b[4]))], as: UTF8.self)).map { (b[1], $0) }
    }
}

public enum Caution: UInt8, CaseIterable, Sendable {
    case panelOff = 0x0A, panelOffAndReconnect = 0x0B, panelOn = 0x0C, panelOnAndReconnect = 0x0D

    public var isAcceptable: Bool { self == .panelOff || self == .panelOn }
}

public enum Loudness: Equatable, Sendable {
    case decibels(Int), notPlaying, inCall, notWorn, notMeasured
}

public struct PairedDevice: Equatable, Sendable, Identifiable {
    public enum List: UInt8, CaseIterable, Sendable { case plain = 0x00, withClass = 0x02 }

    static let addressLength = 17

    public var address: String
    public var name: String
    public var slot: Int
    public var isPlaying: Bool

    public init(address: String, name: String, slot: Int, isPlaying: Bool) {
        self.address = address
        self.name = name
        self.slot = slot
        self.isPlaying = isPlaying
    }

    public var id: String { address }
    public var isConnected: Bool { slot != 0 }
}

public struct HeadphoneState: Equatable, Sendable {
    public var speaksKnownProtocol = false
    public var hasTableTwo = false
    public var model: String?
    public var firmware: String?
    public var colorCode: UInt8?
    public var codec: String?
    public var functions: Set<UInt8> = []
    public var functionsTableTwo: Set<UInt8> = []
    public var battery: Battery?
    public var leftBattery: Battery?
    public var rightBattery: Battery?
    public var caseBattery: Battery?
    public var noiseControl: NoiseControl?
    public var equalizerLayout: EqualizerLayout?
    public var equalizer: Equalizer?
    public var equalizerAvailable: Bool?
    public var bandLabels: [String] = []
    public var dseeName: String?
    public var dsee: Bool?
    public var dseeAvailable: Bool?
    public var backgroundMusic: Bool?
    public var room: Room = .myRoom
    public var backgroundMusicAvailable: Bool?
    public var cinema: Bool?
    public var cinemaAvailable: Bool?
    public var speakToChat: Bool?
    public var autoOff: AutoOff?
    public var autoOffChoices: [AutoOff.Choice] = []
    public var devices: [PairedDevice]?
    public var autoPause: Bool?
    public var headGestures: Bool?
    public var speakToChatDetails: SpeakToChatDetails?
    public var noiseButton: NoiseButton?
    public var sidetone: Bool?
    public var touchPanel: Bool?
    public var voiceGuidance: Bool?
    public var voiceGuidanceVolume: Int?
    public var loudness: Loudness?
    public var measuresLoudness: Bool?
    private var toldAboutMeasuring = false
    private var lastLevel: UInt8?
    private var sameReadings = 0
    public var caution: Caution?
    public private(set) var settingSlots: [GeneralSetting: UInt8] = [:]

    public static let voiceGuidanceVolumes = -2...2
    private static let silentReadingsWhenOff = 5
    private static let sameLevelsWhenOff = 10

    public init() {}

    public init(replies: [(Table, [UInt8])]) {
        replies.forEach { apply($0.0, $0.1) }
    }

    public var batterySources: [Battery.Source] {
        func first(_ choices: [(UInt8, Battery.Source)]) -> Battery.Source? { choices.first { functions.contains($0.0) }?.1 }
        return [first([(0x20, .single), (0x28, .singleWithThreshold)]), first([(0x21, .earbuds), (0x29, .earbudsWithThreshold)]),
                first([(0x22, .chargingCase), (0x2A, .chargingCaseWithThreshold)])].compactMap { $0 }
    }
    public var noiseKind: NoiseControl.Kind? {
        if functions.contains(0x6D) { return .adaptive }
        if functions.contains(0x6B) { return .standard }
        return functions.contains(0x67) ? .ambientOnly : nil
    }
    public var hasNewEqualizer: Bool { functions.contains(0x57) }
    public var supportsEqualizer: Bool { hasNewEqualizer || functions.contains(0x50) }
    public var supportsDSEE: Bool { functions.contains(0xE2) }
    private var knowsEveryListeningMode: Bool { functions.contains(0xE6) && functions.isDisjoint(with: [0xE8, 0xE9]) }
    public var supportsCinema: Bool { knowsEveryListeningMode && functions.contains(0xE5) }
    public var supportsSpeakToChat: Bool { functions.contains(0xFC) }
    public var autoOffKind: AutoOff.Kind? { functions.contains(0x25) ? .wearing : (functions.contains(0x24) ? .timer : nil) }
    public var deviceList: PairedDevice.List? {
        if !functionsTableTwo.isDisjoint(with: [0x32, 0x33]) { return .withClass }
        return functionsTableTwo.contains(0x30) ? .plain : nil
    }
    public var loudnessKind: UInt8? { (UInt8(0x50)...0x53).last { functionsTableTwo.contains($0) }.map { $0 - 0x50 } }
    public var supportsDeviceSwitching: Bool { deviceList != nil && functionsTableTwo.contains(0x31) }
    public var supportsVoiceGuidance: Bool { !functionsTableTwo.isDisjoint(with: [0x41, 0x42]) }
    public var backgroundMusicKind: BackgroundMusicKind? {
        guard knowsEveryListeningMode else { return nil }
        if functions.contains(0xEB) { return .withErrorCode }
        return functions.contains(0xE4) ? .basic : nil
    }

    public var listeningMode: ListeningMode? {
        guard backgroundMusic != nil || cinema != nil else { return nil }
        if backgroundMusic == true { return .backgroundMusic }
        return cinema == true ? .cinema : .standard
    }

    public var detailReads: [Command] {
        var reads: [Command] = [.color] + batterySources.map(Command.battery)
        if functions.contains(0x12) { reads.append(.codec) }
        if let kind = noiseKind { reads.append(.noiseControl(kind)) }
        if supportsEqualizer {
            reads.append(.equalizerLayout)
            if hasNewEqualizer { reads.append(.equalizerBands) }
            reads += [.equalizerAvailable(new: hasNewEqualizer), .equalizer]
        }
        if supportsDSEE { reads += [.dseeName, .dseeAvailable, .dsee] }
        if let kind = backgroundMusicKind { reads += [.backgroundMusicAvailable(kind), .backgroundMusic(kind)] }
        if supportsCinema { reads += [.cinemaAvailable, .cinema] }
        if supportsSpeakToChat { reads.append(.speakToChat) }
        if let kind = autoOffKind { reads += [.autoOffChoices(kind), .autoOff(kind)] }
        if let list = deviceList { reads.append(.devices(list)) }
        if functions.contains(0xF1) { reads.append(.autoPause) }
        if functions.contains(0xFF) { reads.append(.headGestures) }
        if supportsSpeakToChat { reads.append(.speakToChatDetails) }
        if functions.contains(0x69) { reads.append(.noiseButton) }
        reads += GeneralSetting.slots.filter(functions.contains).map(Command.generalSettingName)
        if supportsVoiceGuidance { reads.append(.voiceGuidance) }
        if functionsTableTwo.contains(0x42) { reads.append(.voiceGuidanceVolume) }
        if let kind = loudnessKind { reads.append(.loudness(kind)) }
        return reads
    }

    public var namedSettingReads: [Command] { settingSlots.values.sorted().map(Command.generalSetting) }

    public var equalizerLabels: [String] {
        if !bandLabels.isEmpty { return bandLabels }
        switch equalizerLayout?.bandCount {
        case 6: return ["Bass", "400", "1k", "2.5k", "6.3k", "16k"]
        case 10: return ["31", "63", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]
        default: return []
        }
    }

    public mutating func apply(_ table: Table, _ body: [UInt8]) {
        guard body.count >= 2 else { return }
        switch table {
        case .one: applyTableOne(body)
        case .two: applyTableTwo(body)
        }
    }

    private mutating func applyTableOne(_ b: [UInt8]) {
        switch (b[0], b[1]) {
        case (0x01, 0x00):
            speaksKnownProtocol = Self.isKnownProtocol(b)
            hasTableTwo = speaksKnownProtocol && b[7] == 0
        case (0x05, 0x01): model = Self.text(b) ?? model
        case (0x05, 0x02): firmware = Self.text(b) ?? firmware
        case (0x05, 0x03):
            guard b.count == 4 else { return }
            colorCode = b[3]
        case (0x07, 0x00): functions = Self.functionCodes(b) ?? functions
        case (0x13, 0x02), (0x15, 0x02):
            guard b.count >= 3 else { return }
            codec = [0x01: "SBC", 0x02: "AAC", 0x10: "LDAC", 0x20: "aptX", 0x21: "aptX HD", 0x30: "LC3"][b[2]]
        case (0x21, 0x04), (0x21, 0x05):
            guard b.count >= 3, b.count >= 3 + Int(b[2]) else { return }
            autoOffChoices = b[3..<(3 + Int(b[2]))].compactMap(AutoOff.Choice.init)
        case (0x23, 0x00), (0x25, 0x00), (0x23, 0x08), (0x25, 0x08): battery = Self.battery(b, at: 2) ?? battery
        case (0x23, 0x01), (0x25, 0x01), (0x23, 0x09), (0x25, 0x09):
            guard b.count >= 6, b[2] <= 100, b[4] <= 100 else { return }
            leftBattery = b[2] == 0 ? nil : Self.battery(b, at: 2)
            rightBattery = b[4] == 0 ? nil : Self.battery(b, at: 4)
        case (0x23, 0x02), (0x25, 0x02), (0x23, 0x0A), (0x25, 0x0A): caseBattery = Self.battery(b, at: 2) ?? caseBattery
        case (0x27, 0x04), (0x29, 0x04), (0x27, 0x05), (0x29, 0x05):
            guard b.count >= 4, let current = AutoOff.Choice(rawValue: b[2]) else { return }
            autoOff = AutoOff(current: current, lastTimer: AutoOff.Choice(rawValue: b[3]) ?? .fiveMinutes)
        case (0x51, _): equalizerLayout = EqualizerLayout(reply: b) ?? equalizerLayout
        case (0x53, 0x00), (0x55, 0x00), (0x53, 0x04), (0x55, 0x04): equalizerAvailable = Self.on(b) ?? equalizerAvailable
        case (0x57, 0x00), (0x59, 0x00):
            guard let layout = equalizerLayout, b.count >= 4 else { return }
            if b[3] == 0 {
                equalizer = Equalizer(preset: b[2], decibels: equalizer?.decibels ?? Array(repeating: 0, count: layout.bandCount))
                return
            }
            guard Int(b[3]) == layout.bandCount, b.count >= 4 + layout.bandCount else { return }
            equalizer = Equalizer(preset: b[2], decibels: b[4..<(4 + layout.bandCount)].map { Int($0) - layout.limit })
        case (0x5B, 0x00): applyBandLabels(b)
        case (0x67, 0x17), (0x69, 0x17), (0x67, 0x19), (0x69, 0x19):
            let adaptive = b[1] == 0x19
            guard b.count >= (adaptive ? 9 : 7) else { return }
            noiseControl = NoiseControl(
                mode: b[3] == 0 ? .off : (b[4] == 1 ? .ambient : .noiseCancelling), level: Self.ambientLevel(b[6]),
                focusOnVoice: b[5] == 1, autoAmbient: adaptive && b[7] == 1, sensitivity: adaptive ? b[8] : 0)
        case (0x67, 0x22), (0x69, 0x22):
            guard b.count >= 6 else { return }
            noiseControl = NoiseControl(mode: b[3] == 0 ? .off : .ambient, level: Self.ambientLevel(b[5]), focusOnVoice: b[4] == 1)
        case (0xE1, 0x01):
            guard b.count >= 3 else { return }
            dseeName = [0: "DSEE HX", 1: "DSEE", 2: "DSEE Extreme", 3: "DSEE Ultimate"][b[2]]
        case (0xE3, 0x01), (0xE5, 0x01): dseeAvailable = Self.on(b) ?? dseeAvailable
        case (0xE3, 0x03), (0xE5, 0x03), (0xE3, 0x09), (0xE5, 0x09): backgroundMusicAvailable = Self.on(b) ?? backgroundMusicAvailable
        case (0xE3, 0x04), (0xE5, 0x04): cinemaAvailable = Self.on(b) ?? cinemaAvailable
        case (0xE7, 0x01), (0xE9, 0x01):
            guard b.count >= 3, b[2] <= 1 else { return }
            dsee = b[2] == 1
        case (0xE7, 0x03), (0xE9, 0x03), (0xE7, 0x09), (0xE9, 0x09):
            guard b.count >= 4, let on = Self.on(b) else { return }
            backgroundMusic = on
            room = Room(rawValue: b[3]) ?? room
        case (0xE7, 0x04), (0xE9, 0x04): cinema = Self.on(b) ?? cinema
        case (0xF7, 0x0C), (0xF9, 0x0C): speakToChat = Self.on(b) ?? speakToChat
        case (0xFB, 0x0C), (0xFD, 0x0C):
            guard b.count >= 4, let sensitivity = SpeakToChatDetails.Sensitivity(rawValue: b[2]),
                  let duration = SpeakToChatDetails.Duration(rawValue: b[3]) else { return }
            speakToChatDetails = SpeakToChatDetails(sensitivity: sensitivity, duration: duration)
        case (0xF7, 0x01), (0xF9, 0x01): autoPause = Self.on(b) ?? autoPause
        case (0xF7, 0x0F), (0xF9, 0x0F): headGestures = Self.on(b) ?? headGestures
        case (0x67, 0x30), (0x69, 0x30):
            guard b.count >= 3 else { return }
            noiseButton = NoiseButton(rawValue: b[2])
        case (0x99, 0x00):
            guard b.count >= 4, b[3] == 1 else { return }
            caution = Caution(rawValue: b[2])
        case (0xD1, _):
            if let (slot, setting) = GeneralSetting.named(in: b) { settingSlots[setting] = slot }
        case (0xD7, _), (0xD9, _):
            guard b.count >= 4, b[2] == 0, b[3] <= 1, let setting = settingSlots.first(where: { $0.value == b[1] })?.key else { return }
            switch setting {
            case .sidetone: sidetone = b[3] == 0
            case .touchPanel: touchPanel = b[3] == 0
            }
        default: break
        }
    }

    private mutating func applyTableTwo(_ b: [UInt8]) {
        switch (b[0], b[1]) {
        case (0x07, 0x00): functionsTableTwo = Self.functionCodes(b) ?? functionsTableTwo
        case (0x37, 0x00), (0x39, 0x00), (0x37, 0x02), (0x39, 0x02): devices = Self.parseDevices(b) ?? devices
        case (0x47, 0x01), (0x49, 0x01): voiceGuidance = Self.on(b) ?? voiceGuidance
        case (0x47, 0x20), (0x49, 0x20):
            guard b.count >= 3, Self.voiceGuidanceVolumes.contains(Int(Int8(bitPattern: b[2]))) else { return }
            voiceGuidanceVolume = Int(Int8(bitPattern: b[2]))
        case (0x5B, 0...3):
            guard b.count >= 4 else { return }
            noteLevel(b[2])
            switch b[2] {
            case 0xFF: loudness = [0: .notPlaying, 1: .inCall, 2: .notWorn][b[3]]
            case 0: loudness = .notMeasured
            default: loudness = .decibels(Int(b[2]))
            }
        case (0x59, 0...3):
            guard let on = Self.on(b) else { return }
            measuresLoudness = on
            toldAboutMeasuring = true
        case (0x3D, 0x01):
            guard b.count >= 20, b[2] == 0, devices != nil else { return }
            let playing = String(decoding: b[3..<20], as: UTF8.self)
            for index in devices!.indices { devices![index].isPlaying = devices![index].address == playing }
        default: break
        }
    }

    private mutating func noteLevel(_ level: UInt8) {
        let previous = lastLevel
        lastLevel = level == 0xFF ? nil : level
        sameReadings = level == previous ? sameReadings + 1 : 1
        guard !toldAboutMeasuring, level != 0xFF else { return }
        if let previous, level != previous, level != 0 {
            measuresLoudness = true
        } else if measuresLoudness == nil, sameReadings >= (level == 0 ? Self.silentReadingsWhenOff : Self.sameLevelsWhenOff) {
            measuresLoudness = false
        }
    }

    static func isKnownProtocol(_ b: [UInt8]) -> Bool { b.count == 8 && b[0] == 0x01 && b[1] == 0x00 && b[6] == 0 }

    private static func ambientLevel(_ byte: UInt8) -> Int {
        min(max(Int(byte), NoiseControl.levels.lowerBound), NoiseControl.levels.upperBound)
    }

    private static func battery(_ b: [UInt8], at i: Int) -> Battery? {
        guard b.count >= i + 2, b[i] <= 100 else { return nil }
        return Battery(percent: Int(b[i]), charging: b[i + 1] == 1)
    }

    private static func on(_ b: [UInt8]) -> Bool? {
        guard b.count >= 3, b[2] <= 1 else { return nil }
        return b[2] == 0
    }

    private static func text(_ b: [UInt8]) -> String? {
        guard b.count >= 3, b[2] > 0, b.count >= 3 + Int(b[2]) else { return nil }
        return String(decoding: b[3..<(3 + Int(b[2]))], as: UTF8.self)
    }

    private static func functionCodes(_ b: [UInt8]) -> Set<UInt8>? {
        guard b.count >= 3, b.count >= 3 + Int(b[2]) * 2 else { return nil }
        return Set((0..<Int(b[2])).map { b[3 + $0 * 2] })
    }

    private mutating func applyBandLabels(_ b: [UInt8]) {
        guard b.count >= 3, b.count >= 3 + Int(b[2]) * 3 else { return }
        bandLabels = (0..<Int(b[2])).map {
            let hertz = Int(b[4 + $0 * 3]) << 8 | Int(b[5 + $0 * 3])
            guard hertz >= 1000 else { return "\(hertz)" }
            let tenths = (hertz + 50) / 100
            return tenths % 10 == 0 ? "\(tenths / 10)k" : "\(tenths / 10).\(tenths % 10)k"
        }
    }

    private static func parseDevices(_ b: [UInt8]) -> [PairedDevice]? {
        guard b.count >= 4 else { return nil }
        var devices: [PairedDevice] = []
        let nameStart = PairedDevice.addressLength + (b[1] == PairedDevice.List.withClass.rawValue ? 5 : 2)
        var i = 3
        for _ in 0..<Int(b[2]) {
            guard i + nameStart <= b.count else { return nil }
            let end = i + nameStart + Int(b[i + nameStart - 1])
            guard end <= b.count else { return nil }
            devices.append(PairedDevice(
                address: String(decoding: b[i..<(i + PairedDevice.addressLength)], as: UTF8.self),
                name: String(decoding: b[(i + nameStart)..<end], as: UTF8.self),
                slot: Int(b[i + PairedDevice.addressLength]), isPlaying: false))
            i = end
        }
        guard i + 1 == b.count else { return nil }
        for index in devices.indices {
            devices[index].isPlaying = devices[index].isConnected && devices[index].slot == Int(b[i])
        }
        return devices
    }
}
