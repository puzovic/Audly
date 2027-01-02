import Testing
@testable import HeadphoneLink

func bytes(_ hex: String) -> [UInt8] { hex.split(separator: " ").map { UInt8($0, radix: 16)! } }

func capturedState() -> HeadphoneState {
    var state = HeadphoneState()
    for reply in [
        "01 00 03 00 30 32 00 00", "05 02 05 33 2E 31 2E 35", "23 00 32 00", "13 02 02", "E7 01 00",
        "67 19 01 01 00 00 14 00 00",
        "51 04 0A 0D 09 00 00 30 00 31 00 32 00 33 00 20 00 A0 00 A1 00 A2 00", "E1 01 02",
        "07 00 2D 10 FF 12 FF 13 FF 14 FF 15 FF 16 FF 17 FF 23 FF 25 38 27 FF 20 FF 57 13 56 FF 6D 0B 71 02 90 FF A1 14 C1 FF C2 FF E2 1D F1 3A FC 0D 69 2C F9 43 D1 3D D3 2B 94 FF 41 31 42 3C 44 FF FF 2F D2 22 19 FF EB 10 E5 11 E6 0E E7 1C FD 2D B6 19 B0 44 B2 45 B8 21 B7 17 34 41 F4 25",
        "55 04 00 00", "E3 09 00 00", "E7 09 01 02", "E3 04 00", "E7 04 01", "21 05 02 10 11", "27 05 10 00",
        "57 00 A1 0A 0C 0C 0C 0A 06 02 03 04 05 04", "F7 0C 01 01",
    ] { state.apply(.one, bytes(reply)) }
    return state
}

@Suite struct Frames {
    @Test func escapesReservedBytesAndReadsThemBack() {
        let frame = Frame(type: 0x0C, sequence: 1, body: [0x5B, 0x3C, 0x3D, 0x3E, 0x80])
        let wire = frame.encoded()
        #expect(wire.dropFirst().dropLast().allSatisfy { $0 != 0x3E && $0 != 0x3C })
        var reader = FrameReader()
        #expect(reader.feed(wire) == [frame])
    }

    @Test func readsFramesSplitAnywhereOrJoined() {
        let a = Frame(type: 0x0C, sequence: 0, body: [0x23, 0x00, 0x3E, 0x00]), b = Frame(type: 0x01, sequence: 1, body: [])
        var reader = FrameReader()
        var found: [Frame] = []
        for byte in a.encoded() + b.encoded() { found += reader.feed([byte]) }
        #expect(found == [a, b])
        #expect(reader.feed(a.encoded() + b.encoded()) == [a, b])
    }

    @Test func dropsDamagedFramesAndRecovers() {
        let good = Frame(type: 0x0C, sequence: 0, body: [0x23, 0x00, 0x32, 0x00])
        var damaged = good.encoded()
        damaged[8] ^= 0x01
        var reader = FrameReader()
        #expect(reader.feed(damaged).isEmpty)
        #expect(reader.feed(Array(good.encoded().prefix(6)) + good.encoded()) == [good])
    }
}

@Suite struct Replies {
    @Test func readsCapturedXM6Replies() {
        let state = capturedState()
        #expect(state.speaksKnownProtocol && state.hasTableTwo)
        #expect(state.firmware == "3.1.5")
        #expect(state.battery == Battery(percent: 50, charging: false))
        #expect(state.codec == "AAC")
        #expect(state.dsee == false)
        #expect(state.speakToChat == false)
        #expect(state.equalizerAvailable == true && state.backgroundMusicAvailable == true && state.cinemaAvailable == true)
        #expect(state.listeningMode == .standard && state.room == .cafe && state.backgroundMusicKind == .withErrorCode)
        #expect(state.autoOffChoices == [.whenTakenOff, .never] && state.autoOff == AutoOff(current: .whenTakenOff, lastTimer: .fiveMinutes))
        #expect(state.noiseKind == .adaptive && state.hasNewEqualizer && state.supportsDSEE && state.supportsCinema && state.dseeName == "DSEE Extreme")
        #expect(state.supportsSpeakToChat && state.autoOffKind == .wearing && state.batterySources == [.single])
        #expect(state.noiseControl == NoiseControl(mode: .noiseCancelling, level: 20, focusOnVoice: false))
        #expect(state.equalizerLayout?.bandCount == 10 && state.equalizerLayout?.limit == 6)
        #expect(state.equalizerLayout?.presets.map(\.name) == ["Off", "Heavy", "Clear", "Hard", "Soft", "Game", "Manual", "Custom 1", "Custom 2"])
        #expect(state.equalizer == Equalizer(preset: 0xA1, decibels: [6, 6, 6, 4, 0, -4, -3, -2, -1, -2]))
    }

    @Test func readsCapturedExtraSettings() {
        var state = capturedState()
        #expect(state.detailReads.contains(.autoPause) && state.detailReads.contains(.generalSettingName(0xD3)))
        state.apply(.one, bytes("D7 D1 00 00"))
        #expect(state.sidetone == nil, "ignored until the headphones have named it")
        for reply in [
            "F7 01 00", "F7 0F 01", "FB 0C 00 01", "67 30 02", "D7 D1 00 00", "D7 D3 00 00",
            "D1 D1 00 01 10 53 49 44 45 54 4F 4E 45 5F 53 45 54 54 49 4E 47 18 53 49 44 45 54 4F 4E 45 5F 53 45 54 54 49 4E 47 5F 53 55 4D 4D 41 52 59",
            "D7 D1 00 00", "D1 D3 00 01 13 54 4F 55 43 48 5F 50 41 4E 45 4C 5F 53 45 54 54 49 4E 47 00", "D7 D3 00 01",
        ] { state.apply(.one, bytes(reply)) }
        #expect(state.settingSlots == [.sidetone: 0xD1, .touchPanel: 0xD3])
        #expect(state.namedSettingReads == [.generalSetting(0xD1), .generalSetting(0xD3)], "the two-device setting isn't read")
        for reply in ["47 01 00 01", "47 20 FE", "5B 02 FF 00"] { state.apply(.two, bytes(reply)) }
        #expect(state.autoPause == true && state.headGestures == false && state.sidetone == true && state.touchPanel == false)
        #expect(state.speakToChatDetails == SpeakToChatDetails(sensitivity: .automatic, duration: .standard))
        #expect(state.noiseButton == .cancellingAmbient)
        #expect(state.voiceGuidance == true && state.voiceGuidanceVolume == -2)
        #expect(state.loudness == .notPlaying)
        state.apply(.two, bytes("5B 02 44 FF"))
        #expect(state.loudness == .decibels(68) && state.measuresLoudness == nil, "could be an old level")
    }

    @Test func readsLoudnessWhileSafeListeningChanges() {
        var state = HeadphoneState()
        func after(_ reply: String) -> (Loudness?, Bool?) {
            state.apply(.two, bytes(reply))
            return (state.loudness, state.measuresLoudness)
        }
        #expect(after("5B 02 FF 00") == (.notPlaying, nil), "says nothing about Safe Listening")
        #expect(after("57 02 00") == (.notPlaying, nil), "the headphones answer this whether it's on or off")
        #expect(after("5B 02 00 03") == (.notMeasured, nil), "not 0 dB, and maybe only a silent moment")
        for _ in 0..<3 { #expect(after("5B 02 00 03") == (.notMeasured, nil), "a song can start this slowly") }
        #expect(after("5B 02 FF 00") == (.notPlaying, nil))
        for _ in 0..<4 { #expect(after("5B 02 00 03") == (.notMeasured, nil), "counts again after a pause") }
        #expect(after("5B 02 00 03") == (.notMeasured, false), "silent for too long")
        #expect(after("59 02 00 01") == (.notMeasured, true))
        #expect(after("5B 02 00 03") == (.notMeasured, true), "on, but no level yet")
        #expect(after("5B 02 31 03") == (.decibels(49), true))
        #expect(after("59 02 01 01") == (.decibels(49), false))
        #expect(after("5B 02 38 03") == (.decibels(56), false), "a late level doesn't mean it's on")
        #expect(after("59 02 00 01") == (.decibels(56), true))

        var connected = HeadphoneState()
        for _ in 0..<5 { connected.apply(.two, bytes("5B 02 00 03")) }
        connected.apply(.two, bytes("5B 02 38 03"))
        #expect(connected.measuresLoudness == true, "it was on all along, during a silent moment")

        var frozen = HeadphoneState()
        for _ in 0..<9 { frozen.apply(.two, bytes("5B 02 43 03")) }
        #expect(frozen.loudness == .decibels(67) && frozen.measuresLoudness == nil, "loud music can stay at one level for a while")
        frozen.apply(.two, bytes("5B 02 43 03"))
        #expect(frozen.measuresLoudness == false, "the headphones repeat the last level when it's off")
        frozen.apply(.two, bytes("5B 02 41 03"))
        #expect(frozen.measuresLoudness == true)
        for _ in 0..<9 { frozen.apply(.two, bytes("5B 02 41 03")) }
        #expect(frozen.measuresLoudness == true, "steady music doesn't switch it off")
        #expect(Command.setMeasuresLoudness(true, 2).body == bytes("58 02 00 01") && Command.setMeasuresLoudness(false, 2).body == bytes("58 02 01 01"))
    }

    @Test func ignoresNumberedSettingsWithAnotherName() {
        var state = HeadphoneState()
        state.apply(.one, bytes("D1 D3 00 01 12 4D 55 4C 54 49 50 4F 49 4E 54 5F 53 45 54 54 49 4E 47 00"))
        state.apply(.one, bytes("D7 D3 00 00"))
        #expect(state.touchPanel == nil)
    }

    @Test func readsTheColour() {
        var state = HeadphoneState()
        state.apply(.one, bytes("05 03 30"))
        #expect(state.colorCode == nil, "a short reply is ignored")
        state.apply(.one, bytes("05 03 30 03"))
        #expect(state.colorCode == 3, "a silver XM6")
        #expect(state.detailReads.first == .color, "asked first, so the right colour shows at once")
    }

    @Test func readsDeviceList() {
        func device(_ address: String, _ slot: UInt8, _ name: String) -> [UInt8] {
            Array(address.utf8) + [slot, 0, 0, 0, UInt8(name.utf8.count)] + Array(name.utf8)
        }
        let body: [UInt8] = [0x37, 0x02, 3] + device("00:00:00:00:00:01", 1, "Mac") + device("00:00:00:00:00:02", 2, "Phone")
            + device("00:00:00:00:00:03", 0, "Tablet") + [2]
        var state = HeadphoneState()
        state.apply(.two, body)
        #expect(state.devices?.map(\.name) == ["Mac", "Phone", "Tablet"])
        #expect(state.devices?.map(\.isPlaying) == [false, true, false])
        #expect(state.devices?.map(\.isConnected) == [true, true, false])
        state.apply(.two, Array(body.dropLast(4)))
        #expect(state.devices?.count == 3, "a cut-off list is ignored")
        state.apply(.two, [0x3D, 0x01, 0x00] + Array("00:00:00:00:00:01".utf8))
        #expect(state.devices?.map(\.isPlaying) == [true, false, false])
        state.apply(.two, [0x3D, 0x01, 0x01] + Array("00:00:00:00:00:02".utf8))
        #expect(state.devices?.map(\.isPlaying) == [true, false, false], "a failed switch changes nothing")
    }

    @Test func neverCrashesOnShortOrOddReplies() {
        let start = capturedState()
        for opcode in UInt8.min...UInt8.max {
            for second in [0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x09, 0x0C, 0x0F, 0x19, 0x20, 0x30, 0xD1, 0xD3] as [UInt8] {
                for length in 0...12 {
                    for fill in [0x00, 0x01, 0xFF] as [UInt8] {
                        var state = start
                        let body = Array(([opcode, second] + Array(repeating: fill, count: 10)).prefix(length))
                        state.apply(.one, body)
                        state.apply(.two, body)
                    }
                }
            }
        }
    }
}

@Suite struct Changes {
    let layout = capturedState().equalizerLayout!

    @Test func buildsTheMessagesConfirmedOnRealHeadphones() {
        #expect(Command.setNoiseControl(.init(mode: .noiseCancelling, level: 20, focusOnVoice: true), .adaptive).body == bytes("68 19 01 01 00 00 14 00 00"))
        #expect(Command.setNoiseControl(.init(mode: .ambient, level: 12, focusOnVoice: true), .adaptive).body == bytes("68 19 01 01 01 01 0C 00 00"))
        #expect(Command.setNoiseControl(.init(mode: .off, level: 0, focusOnVoice: false), .adaptive).body == bytes("68 19 01 00 00 00 01 00 00"))
        #expect(Command.setEqualizerPreset(0xA1).body == bytes("58 00 A1 00"))
        #expect(Command.setEqualizerCurve([6, 0, 0, 0, 0, 0, 0, 0, 0, -9], in: 0xA0, layout: layout)?.body == bytes("58 00 A0 0A 0C 06 06 06 06 06 06 06 06 00"))
        #expect(Command.setEqualizerCurve([0], in: 0xA0, layout: layout) == nil)
        #expect(Command.setEqualizerCurve(Array(repeating: 0, count: 10), in: 0x30, layout: layout) == nil, "Sony's own presets are fixed")
        #expect(layout.slotForCurve(selected: 0xA1) == 0xA1 && layout.slotForCurve(selected: 0x30) == 0xA0 && layout.slotForCurve(selected: 0xA3) == 0xA0)
        #expect(Command.setDSEE(true).body == bytes("E8 01 01"))
    }

    @Test func buildsTheOtherChanges() {
        #expect(Command.setSpeakToChat(true).body == bytes("F8 0C 00 01"))
        #expect(Command.setSpeakToChat(false).body == bytes("F8 0C 01 01"))
        #expect(Command.setBackgroundMusic(true, room: .cafe, kind: .withErrorCode).body == bytes("E8 09 00 02"))
        #expect(Command.setCinema(false).body == bytes("E8 04 01"))
        let off = AutoOff(current: .thirtyMinutes, lastTimer: .thirtyMinutes)
        #expect(Command.setAutoOff(off.choosing(.never), .wearing).body == bytes("28 05 11 01"))
        #expect(Command.setAutoOff(off.choosing(.oneHour), .wearing).body == bytes("28 05 02 02"))
        #expect(Command.playFrom(address: "00:00:00:00:00:01")?.table == .two)
        #expect(Command.playFrom(address: "nonsense") == nil)
    }

    @Test func buildsTheExtraSettings() {
        #expect(Command.setAutoPause(true).body == bytes("F8 01 00") && Command.setAutoPause(false).body == bytes("F8 01 01"))
        #expect(Command.setHeadGestures(true).body == bytes("F8 0F 00"))
        #expect(Command.setSpeakToChatDetails(.init(sensitivity: .low, duration: .untilTapped)).body == bytes("FC 0C 02 03"))
        #expect(Command.setNoiseButton(.cancellingAmbientOff).body == bytes("68 30 01"))
        #expect(Command.setGeneralSetting(0xD1, false).body == bytes("D8 D1 00 01"))
        #expect(Command.setGeneralSetting(0xD3, true).body == bytes("D8 D3 00 00"))
        #expect(Command.setVoiceGuidance(false).body == bytes("48 01 01") && Command.setVoiceGuidance(false).table == .two)
        #expect(Command.setVoiceGuidanceVolume(-9).body == bytes("48 20 FE 00"))
        let automatic = NoiseControl(mode: .ambient, level: 20, focusOnVoice: false, autoAmbient: true, sensitivity: 2)
        #expect(Command.setNoiseControl(automatic, .adaptive).body == bytes("68 19 01 01 01 00 14 01 02"))
    }

    @Test func agreesOnlyToQuestionsThatKeepTheConnection() {
        var state = HeadphoneState()
        state.apply(.one, bytes("99 00 0A 01"))
        #expect(state.caution == .panelOff)
        #expect(Command.answer(.panelOff).body == bytes("98 00 0A 01"))
        #expect(Command.answer(.panelOn).body == bytes("98 00 0C 01"))
        #expect(Command.answer(.panelOffAndReconnect).body == bytes("98 00 0B 00"), "declined")
        #expect(Command.answer(.panelOnAndReconnect).body == bytes("98 00 0D 00"), "declined")
        state.apply(.one, bytes("99 00 06 01"))
        #expect(state.caution == nil)
    }

    @Test func connectingChangesNothing() {
        let state = capturedState()
        let sent: [Command] = [.hello, .introduction, .model, .firmware, .functions, .functionsTableTwo] + state.detailReads + state.namedSettingReads
        #expect(state.detailReads.count > 20, "a full XM6")
        #expect(sent.filter(\.isWrite).isEmpty)
    }

    @Test func everyBuildableMessageIsAllowedAndSafe() {
        var all: [Command] = [.hello, .introduction, .model, .firmware, .color, .functions, .functionsTableTwo, .codec,
            .equalizerLayout, .equalizerAvailable(new: true), .equalizerAvailable(new: false), .equalizer, .equalizerBands,
            .dseeName, .dseeAvailable, .dsee, .cinemaAvailable, .cinema, .speakToChat, .autoPause, .headGestures, .speakToChatDetails,
            .noiseButton, .voiceGuidance, .voiceGuidanceVolume,
            .playFrom(address: "00:00:00:00:00:01")!]
        for on in [true, false] {
            all += [.setDSEE(on), .setCinema(on), .setSpeakToChat(on), .setAutoPause(on), .setHeadGestures(on), .setVoiceGuidance(on)]
            for kind in UInt8(0)...3 { all += [.setMeasuresLoudness(on, kind), .loudness(kind)] }
            for slot in [0xD1, 0xD3] as [UInt8] { all.append(.setGeneralSetting(slot, on)) }
            for room in Room.allCases {
                for kind in [BackgroundMusicKind.basic, .withErrorCode] {
                    all += [.setBackgroundMusic(on, room: room, kind: kind), .backgroundMusic(kind), .backgroundMusicAvailable(kind)]
                }
            }
        }
        for slot in GeneralSetting.slots { all += [.generalSetting(slot), .generalSettingName(slot)] }
        all += Battery.Source.allCases.map(Command.battery) + PairedDevice.List.allCases.map(Command.devices)
        all += NoiseButton.allCases.map(Command.setNoiseButton) + (-200...200).map(Command.setVoiceGuidanceVolume)
        for sensitivity in SpeakToChatDetails.Sensitivity.allCases {
            for duration in SpeakToChatDetails.Duration.allCases { all.append(.setSpeakToChatDetails(.init(sensitivity: sensitivity, duration: duration))) }
        }
        all += Caution.allCases.map(Command.answer) + [.answerQuestions(true), .answerQuestions(false)]
        all += layout.presets.map { .setEqualizerPreset($0.id) }
        for slot in [0xA0, 0xA1, 0xA2] as [UInt8] { all += [-99, 0, 99].map { .setEqualizerCurve(Array(repeating: $0, count: 10), in: slot, layout: layout)! } }
        for kind in AutoOff.Kind.allCases {
            all += [.autoOff(kind), .autoOffChoices(kind)]
            for current in AutoOff.Choice.allCases { for last in AutoOff.Choice.allCases { all.append(.setAutoOff(.init(current: current, lastTimer: last), kind)) } }
        }
        for kind in NoiseControl.Kind.allCases {
            all.append(.noiseControl(kind))
            for mode in NoiseControl.Mode.allCases { for level in -5...300 { all.append(.setNoiseControl(.init(mode: mode, level: level, focusOnVoice: true), kind)) } }
        }
        let safety = safety(greeting: "01 00 03 00 30 32 00 00", names: [(0xD1, "SIDETONE_SETTING"), (0xD2, "MULTIPOINT_SETTING"), (0xD3, "TOUCH_PANEL_SETTING")])
        for command in all {
            #expect(safety.allows(command), "\(command.body)")
            guard command.table == .one else { continue }
            #expect(![0x24, 0x2D, 0x34, 0x38, 0x3E, 0xC4].contains(command.body[0]))
            if command.body[0] == 0x98 { #expect((0x0A...0x0D).contains(command.body[2]), "only touch panel questions") }
            if command.body[0] == 0xF8 { #expect([0x01, 0x0C, 0x0F].contains(command.body[1]), "never reset, which is F8 09") }
        }
        #expect(!safety.allows(.setGeneralSetting(0xD2, false)), "never the two-device setting")
        #expect(!safety.allows(.setGeneralSetting(0xD4, false)), "nor one without a name")
        #expect(!safety.allows(.setEqualizerPreset(0x99)), "nor a preset the headphones didn't list")
        let sixBands = EqualizerLayout(bandCount: 6, limit: 10, presets: layout.presets)
        #expect(!safety.allows(.setEqualizerCurve([0, 0, 0, 0, 0, 0], in: 0xA0, layout: sixBands)!), "nor a curve of another shape")
        let louder = EqualizerLayout(bandCount: 10, limit: 10, presets: layout.presets)
        #expect(!safety.allows(.setEqualizerCurve(Array(repeating: 10, count: 10), in: 0xA0, layout: louder)!), "nor levels out of range")
    }

    @Test func sendsOlderHeadphonesNothingButTheGreeting() {
        let questions: [Command] = [.battery(.single), .introduction, .model, .functions, .functionsTableTwo, .noiseControl(.standard), .setDSEE(true)]
        for greeting in [nil, "01 00 01 00", "01 00 40 10", "01 00 03 00 30 32 01 00", "01 00 03 00 30 32 00"] {
            let safety = safety(greeting: greeting)
            #expect(safety.allows(.hello))
            for question in questions { #expect(!safety.allows(question), "\(greeting ?? "no answer yet"): \(question.body)") }
        }
        let headset = FakeHeadset(greeting: nil)
        var result: Result<Void, LinkError>?
        headset.link.send(.battery(.single)) { result = $0 }
        #expect(headset.received.isEmpty)
        if case .failure(.refused)? = result {} else { Issue.record("expected a refusal") }
    }
}

func nameReply(_ slot: UInt8, _ name: String) -> [UInt8] { [0xD1, slot, 0, 1, UInt8(name.utf8.count)] + Array(name.utf8) + [0] }

func safety(greeting: String?, names: [(UInt8, String)] = []) -> Safety {
    var safety = Safety()
    if let greeting { safety.observe(.one, bytes(greeting)) }
    safety.observe(.one, bytes("51 04 0A 0D 09 00 00 30 00 31 00 32 00 33 00 20 00 A0 00 A1 00 A2 00"))
    for (slot, name) in names { safety.observe(.one, nameReply(slot, name)) }
    return safety
}

final class FakeHeadset {
    var time = 0.0
    lazy var link = Link(clock: { [unowned self] in time })
    var received: [Frame] = []
    var sentAcks: [UInt8] = []
    var replies: [[UInt8]: [UInt8]] = [:]
    var repliesTableTwo: [[UInt8]: [UInt8]] = [:]
    var answers = true
    private var reader = FrameReader()
    private var sequence: UInt8 = 0
    private var outbox: [[UInt8]] = []

    init(greeting: String? = "01 00 03 00 30 32 00 00") {
        link.write = { [unowned self] bytes in
            for frame in reader.feed(bytes) {
                if frame.isAck { sentAcks.append(frame.sequence); continue }
                received.append(frame)
                guard answers else { continue }
                outbox.append(Frame(type: 0x01, sequence: 1 - frame.sequence, body: []).encoded())
                if let reply = (frame.type == Table.two.rawValue ? repliesTableTwo : replies)[frame.body] { outbox.append(message(reply, type: frame.type)) }
            }
        }
        if let greeting {
            link.receive(message(bytes(greeting)))
            (sentAcks, sequence) = ([], 0)
        }
    }

    func message(_ body: [UInt8], type: UInt8 = 0x0C) -> [UInt8] {
        defer { sequence = 1 - sequence }
        return Frame(type: type, sequence: sequence, body: body).encoded()
    }

    func deliver() { while !outbox.isEmpty { link.receive(outbox.removeFirst()) } }
}

@Suite struct Conversations {
    @Test func sendsOneMessageAtATimeWithAlternatingSequence() {
        let headset = FakeHeadset()
        headset.replies = [[0x22, 0x00]: bytes("23 00 32 00"), [0x12, 0x02]: bytes("13 02 02")]
        var done: [String] = []
        headset.link.send(.battery(.single)) { _ in done.append("battery") }
        headset.link.send(.setDSEE(true)) { _ in done.append("dsee") }
        headset.link.send(.codec) { _ in done.append("codec") }
        #expect(headset.received.count == 1)
        headset.deliver()
        #expect(done == ["battery", "dsee", "codec"])
        #expect(headset.received.map(\.sequence) == [0, 1, 0])
        #expect(headset.sentAcks == [1, 0], "each reply is acknowledged")
        #expect(headset.link.isIdle)
    }

    @Test func acknowledgesRepeatsButReportsThemOnce() {
        let headset = FakeHeadset()
        var messages = 0
        headset.link.onMessage = { _, _ in messages += 1 }
        let notification = headset.message(bytes("25 00 31 00"))
        headset.link.receive(notification)
        headset.link.receive(notification)
        #expect(messages == 1 && headset.sentAcks.count == 2)
    }

    @Test func missingReplyKeepsTheChannelButMissingAnswerBreaksIt() {
        let headset = FakeHeadset()
        var results: [Result<Void, LinkError>] = []
        var broken = 0
        headset.link.onBroken = { broken += 1 }
        headset.link.send(.battery(.single)) { results.append($0) }
        headset.deliver()
        headset.time = 4
        headset.link.tick()
        #expect(results.count == 1 && broken == 0)
        if case .failure(let error) = results[0] { #expect(error == .noReply) } else { Issue.record("expected a failure") }

        var order: [String] = []
        headset.link.onBroken = { broken += 1; order.append("broken") }
        headset.answers = false
        headset.link.send(.battery(.single)) { results.append($0); order.append("failed") }
        headset.link.send(.codec) { results.append($0); order.append("failed") }
        headset.time = 8
        headset.link.tick()
        #expect(results.count == 3 && broken == 1, "everything waiting fails")
        #expect(order == ["broken", "failed", "failed"], "nothing acts on a failed message before it knows the connection is gone")
        headset.link.send(.battery(.single)) { results.append($0) }
        #expect(results.count == 4)
    }
}
