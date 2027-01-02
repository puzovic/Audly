public struct Command: Hashable, Sendable {
    public let table: Table
    public let body: [UInt8]
    let replyOpcode: UInt8?
    let replySubtype: UInt8?

    private init(read body: [UInt8], table: Table = .one, matchSubtype: Bool = true) {
        self.table = table
        self.body = body
        replyOpcode = body[0] + 1
        replySubtype = matchSubtype ? body[1] : nil
    }

    private init(write body: [UInt8], table: Table = .one) {
        self.table = table
        self.body = body
        replyOpcode = nil
        replySubtype = nil
    }

    public var isWrite: Bool { replyOpcode == nil }

    public var revealsControl: Bool {
        switch table {
        case .one: return !isWrite && [0x26, 0x50, 0x56, 0x66, 0xE6, 0xF6].contains(body[0])
        case .two: return self == .functionsTableTwo
        }
    }
}

extension Command {
    public static let hello = Command(read: [0x00, 0x00])
    public static let introduction = Command(read: [0x02, 0x00])
    public static let model = Command(read: [0x04, 0x01])
    public static let firmware = Command(read: [0x04, 0x02])
    public static let color = Command(read: [0x04, 0x03])
    public static let functions = Command(read: [0x06, 0x00])
    public static let functionsTableTwo = Command(read: [0x06, 0x00], table: .two)
    public static let codec = Command(read: [0x12, 0x02])
    public static func battery(_ source: Battery.Source) -> Command { Command(read: [0x22, source.rawValue]) }
    public static func autoOffChoices(_ kind: AutoOff.Kind) -> Command { Command(read: [0x20, kind.rawValue]) }
    public static func autoOff(_ kind: AutoOff.Kind) -> Command { Command(read: [0x26, kind.rawValue]) }
    public static let equalizerLayout = Command(read: [0x50, 0x00, 0x01], matchSubtype: false)
    public static func equalizerAvailable(new: Bool) -> Command { Command(read: [0x52, new ? 0x04 : 0x00]) }
    public static let equalizer = Command(read: [0x56, 0x00])
    public static let equalizerBands = Command(read: [0x5A, 0x00])
    public static func noiseControl(_ kind: NoiseControl.Kind) -> Command { Command(read: [0x66, kind.rawValue]) }
    public static let dseeName = Command(read: [0xE0, 0x01])
    public static let dseeAvailable = Command(read: [0xE2, 0x01])
    public static let dsee = Command(read: [0xE6, 0x01])
    public static func backgroundMusicAvailable(_ kind: BackgroundMusicKind) -> Command { Command(read: [0xE2, kind.rawValue]) }
    public static func backgroundMusic(_ kind: BackgroundMusicKind) -> Command { Command(read: [0xE6, kind.rawValue]) }
    public static let cinemaAvailable = Command(read: [0xE2, 0x04])
    public static let cinema = Command(read: [0xE6, 0x04])
    public static let speakToChat = Command(read: [0xF6, 0x0C])
    public static func devices(_ list: PairedDevice.List) -> Command { Command(read: [0x36, list.rawValue], table: .two) }
    public static let autoPause = Command(read: [0xF6, 0x01])
    public static let headGestures = Command(read: [0xF6, 0x0F])
    public static let speakToChatDetails = Command(read: [0xFA, 0x0C])
    public static let noiseButton = Command(read: [0x66, 0x30])
    public static func generalSettingName(_ slot: UInt8) -> Command { Command(read: [0xD0, slot, 0x01]) }
    public static func generalSetting(_ slot: UInt8) -> Command { Command(read: [0xD6, slot]) }
    public static let voiceGuidance = Command(read: [0x46, 0x01], table: .two)
    public static let voiceGuidanceVolume = Command(read: [0x46, 0x20], table: .two)
    public static func loudness(_ kind: UInt8) -> Command { Command(read: [0x5A, kind], table: .two) }
}

extension Command {
    public static func setNoiseControl(_ value: NoiseControl, _ kind: NoiseControl.Kind) -> Command {
        let on: UInt8 = value.mode == .off ? 0 : 1
        let ambient: UInt8 = value.mode == .ambient ? 1 : 0
        let voice: UInt8 = value.mode == .ambient && value.focusOnVoice ? 1 : 0
        let level = UInt8(min(max(value.level, NoiseControl.levels.lowerBound), NoiseControl.levels.upperBound))
        let start = [0x68, kind.rawValue, 0x01, on]
        switch kind {
        case .standard: return Command(write: start + [ambient, voice, level])
        case .adaptive: return Command(write: start + [ambient, voice, level, value.autoAmbient ? 1 : 0, min(value.sensitivity, 2)])
        case .ambientOnly: return Command(write: start + [voice, level])
        }
    }

    public static func setEqualizerPreset(_ preset: UInt8) -> Command {
        Command(write: [0x58, 0x00, preset, 0x00])
    }

    public static func setEqualizerCurve(_ decibels: [Int], in slot: UInt8, layout: EqualizerLayout) -> Command? {
        guard decibels.count == layout.bandCount, layout.keepsCurve(in: slot) else { return nil }
        let limit = layout.limit
        return Command(write: [0x58, 0x00, slot, UInt8(layout.bandCount)]
            + decibels.map { UInt8(min(max($0, -limit), limit) + limit) })
    }

    public static func setDSEE(_ on: Bool) -> Command {
        Command(write: [0xE8, 0x01, on ? 1 : 0])
    }

    public static func setBackgroundMusic(_ on: Bool, room: Room, kind: BackgroundMusicKind) -> Command {
        Command(write: [0xE8, kind.rawValue, on ? 0 : 1, room.rawValue])
    }

    public static func setCinema(_ on: Bool) -> Command {
        Command(write: [0xE8, 0x04, on ? 0 : 1])
    }

    public static func setSpeakToChat(_ on: Bool) -> Command {
        Command(write: [0xF8, 0x0C, on ? 0 : 1, 0x01])
    }

    public static func setAutoPause(_ on: Bool) -> Command { Command(write: [0xF8, 0x01, on ? 0 : 1]) }
    public static func setHeadGestures(_ on: Bool) -> Command { Command(write: [0xF8, 0x0F, on ? 0 : 1]) }

    public static func setSpeakToChatDetails(_ value: SpeakToChatDetails) -> Command {
        Command(write: [0xFC, 0x0C, value.sensitivity.rawValue, value.duration.rawValue])
    }

    public static func setNoiseButton(_ value: NoiseButton) -> Command { Command(write: [0x68, 0x30, value.rawValue]) }

    public static func setGeneralSetting(_ slot: UInt8, _ on: Bool) -> Command {
        Command(write: [0xD8, slot, 0x00, on ? 0 : 1])
    }

    public static func answerQuestions(_ on: Bool) -> Command { Command(write: [0x94, 0x00, on ? 0 : 1]) }

    public static func answer(_ caution: Caution) -> Command {
        Command(write: [0x98, 0x00, caution.rawValue, caution.isAcceptable ? 1 : 0])
    }

    public static func setVoiceGuidance(_ on: Bool) -> Command { Command(write: [0x48, 0x01, on ? 0 : 1], table: .two) }

    public static func setMeasuresLoudness(_ on: Bool, _ kind: UInt8) -> Command {
        Command(write: [0x58, kind, on ? 0 : 1, 0x01], table: .two)
    }

    public static func setVoiceGuidanceVolume(_ volume: Int) -> Command {
        let limits = HeadphoneState.voiceGuidanceVolumes
        let value = Int8(min(max(volume, limits.lowerBound), limits.upperBound))
        return Command(write: [0x48, 0x20, UInt8(bitPattern: value), 0x00], table: .two)
    }

    public static func setAutoOff(_ value: AutoOff, _ kind: AutoOff.Kind) -> Command {
        Command(write: [0x28, kind.rawValue, value.current.rawValue, value.lastTimer.rawValue])
    }

    public static func playFrom(address: String) -> Command? {
        let bytes = Array(address.utf8)
        guard bytes.count == PairedDevice.addressLength else { return nil }
        return Command(write: [0x3C, 0x01] + bytes, table: .two)
    }
}

struct Safety {
    private var speaksKnownProtocol = false
    private var slots: Set<UInt8> = []
    private var equalizer: EqualizerLayout?

    private static let forbiddenInTableOne: Set<UInt8> = [0x24, 0x34, 0x38, 0x3E, 0x2D, 0xC4]

    mutating func observe(_ table: Table, _ body: [UInt8]) {
        guard table == .one, body.count >= 2 else { return }
        if body[0] == 0x01, body[1] == 0x00 { speaksKnownProtocol = HeadphoneState.isKnownProtocol(body) }
        if body[0] == 0x51 { equalizer = EqualizerLayout(reply: body) ?? equalizer }
        if body[0] == 0xD1 {
            slots.remove(body[1])
            if let named = GeneralSetting.named(in: body) { slots.insert(named.slot) }
        }
    }

    func allows(_ command: Command) -> Bool {
        let body = command.body
        guard body.count >= 2 else { return false }
        guard speaksKnownProtocol else { return command.table == .one && body == [0x00, 0x00] }
        switch (command.table, command.isWrite) {
        case (.one, _) where Self.forbiddenInTableOne.contains(body[0]): return false
        case (.one, false): return Self.allowsRead(body)
        case (.one, true): return allowsWrite(body)
        case (.two, false):
            return [[0x06, 0x00], [0x36, 0x00], [0x36, 0x02], [0x46, 0x01], [0x46, 0x20], [0x5A, 0], [0x5A, 1], [0x5A, 2], [0x5A, 3]].contains(body)
        case (.two, true):
            switch (body[0], body[1]) {
            case (0x3C, 0x01): return body.count == 19
            case (0x48, 0x01): return body.count == 3 && body[2] <= 1
            case (0x58, 0...3): return body.count == 4 && body[2] <= 1 && body[3] == 1
            case (0x48, 0x20): return body.count == 4 && [0xFE, 0xFF, 0, 1, 2].contains(body[2]) && body[3] == 0
            default: return false
            }
        }
    }

    private static func allowsRead(_ body: [UInt8]) -> Bool {
        switch body[0] {
        case 0x02: return body == [0x02, 0x00]
        case 0x22: return body.count == 2 && [0x00, 0x01, 0x02, 0x08, 0x09, 0x0A].contains(body[1])
        case 0xD0, 0xD6: return GeneralSetting.slots.contains(body[1])
        default: return [0x00, 0x04, 0x06, 0x12, 0x20, 0x26, 0x50, 0x52, 0x56, 0x5A, 0x66, 0xE0, 0xE2, 0xE6, 0xF6, 0xFA].contains(body[0])
        }
    }

    private func allowsWrite(_ body: [UInt8]) -> Bool {
        switch (body[0], body[1]) {
        case (0xF8, _):
            return [[0xF8, 0x0C, 0, 1], [0xF8, 0x0C, 1, 1], [0xF8, 0x01, 0], [0xF8, 0x01, 1], [0xF8, 0x0F, 0], [0xF8, 0x0F, 1]].contains(body)
        case (0xFC, 0x0C): return body.count == 4 && body[2] <= 2 && body[3] <= 3
        case (0x68, 0x17): return body.count == 7 && Self.areSwitches(body[2...5]) && Self.isLevel(body[6])
        case (0x68, 0x19): return body.count == 9 && Self.areSwitches(body[2...5]) && Self.isLevel(body[6]) && body[7] <= 1 && body[8] <= 2
        case (0x68, 0x22): return body.count == 6 && Self.areSwitches(body[2...4]) && Self.isLevel(body[5])
        case (0x68, 0x30): return body.count == 3 && (1...4).contains(body[2])
        case (0x28, 0x04), (0x28, 0x05): return body.count == 4 && AutoOff.Choice(rawValue: body[2]) != nil && AutoOff.Choice(rawValue: body[3]) != nil
        case (0x94, 0x00): return body.count == 3 && body[2] <= 1
        case (0x98, _): return [[0x98, 0, 0x0A, 1], [0x98, 0, 0x0C, 1], [0x98, 0, 0x0B, 0], [0x98, 0, 0x0D, 0]].contains(body)
        case (0xD8, _): return body.count == 4 && slots.contains(body[1]) && body[2] == 0 && body[3] <= 1
        case (0x58, 0x00): return allowsEqualizer(body)
        case (0xE8, 0x01), (0xE8, 0x04): return body.count == 3 && body[2] <= 1
        case (0xE8, 0x03), (0xE8, 0x09): return body.count == 4 && body[2] <= 1 && Room(rawValue: body[3]) != nil
        default: return false
        }
    }

    private func allowsEqualizer(_ body: [UInt8]) -> Bool {
        guard let equalizer, body.count >= 4 else { return false }
        if body[3] == 0 { return body.count == 4 && equalizer.presets.contains { $0.id == body[2] } }
        return equalizer.keepsCurve(in: body[2]) && Int(body[3]) == equalizer.bandCount && body.count == 4 + equalizer.bandCount
            && body[4...].allSatisfy { Int($0) <= 2 * equalizer.limit }
    }

    private static func areSwitches(_ bytes: ArraySlice<UInt8>) -> Bool { bytes.allSatisfy { $0 <= 1 } }
    private static func isLevel(_ byte: UInt8) -> Bool { NoiseControl.levels.contains(Int(byte)) }
}
