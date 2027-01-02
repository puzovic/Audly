import Testing
@testable import HeadphoneLink

struct Capture {
    var one: [String: String]
    var two: [String: String]

    func connect() -> (state: HeadphoneState, headset: FakeHeadset, unanswered: Set<[UInt8]>) {
        let headset = FakeHeadset(greeting: nil)
        for (question, answer) in one { headset.replies[bytes(question)] = bytes(answer) }
        for (question, answer) in two { headset.repliesTableTwo[bytes(question)] = bytes(answer) }
        var state = HeadphoneState()
        var unanswered: Set<[UInt8]> = []
        headset.link.onMessage = { state.apply($0, $1) }
        func ask(_ commands: [Command]) {
            for command in commands {
                #expect(!command.isWrite)
                headset.link.send(command) { if case .failure = $0 { unanswered.insert(command.body) } }
                headset.deliver()
                if !headset.link.isIdle { headset.time += Link.timeout + 1; headset.link.tick() }
            }
        }
        ask([.hello])
        ask([.introduction, .model])
        ask([.firmware, .functions] + (state.hasTableTwo ? [.functionsTableTwo] : []))
        ask(state.detailReads)
        ask(state.namedSettingReads)
        return (state, headset, unanswered)
    }

    static func text(_ start: String, _ text: String) -> String {
        start + " " + ([UInt8(text.utf8.count)] + Array(text.utf8)).map { String($0, radix: 16) }.joined(separator: " ")
    }
    static func name(_ slot: UInt8, _ name: String) -> String { nameReply(slot, name).map { String($0, radix: 16) }.joined(separator: " ") }
    static func functions(_ codes: String) -> String {
        let codes = codes.split(separator: " ")
        return "07 00 \(String(codes.count, radix: 16)) " + codes.map { "\($0) FF" }.joined(separator: " ")
    }
    static func devices(_ list: UInt8, _ names: [(String, UInt8)], playing: UInt8) -> String {
        var bytes: [UInt8] = [0x37, list, UInt8(names.count)]
        for (index, device) in names.enumerated() {
            bytes += Array("00:00:00:00:00:0\(index + 1)".utf8)
            bytes.append(device.1)
            if list == 2 { bytes += [0x6C, 0x01, 0x04] }
            bytes.append(UInt8(device.0.utf8.count))
            bytes += Array(device.0.utf8)
        }
        bytes.append(playing)
        return bytes.map { String($0, radix: 16) }.joined(separator: " ")
    }
    static let sixBands = "51 00 06 15 0C 00 00 10 00 11 00 12 00 13 00 14 00 15 00 16 00 17 00 A0 00 A1 00 A2 00"

    static let wh1000xm5 = Capture(one: [
        "00 00": "01 00 03 00 20 16 00 00", "02 00": "03 00 03 00", "04 02": text("05 02", "2.5.1"), "04 01": text("05 01", "WH-1000XM5"), "04 03": "05 03 30 03",
        "06 00": functions("10 12 13 14 23 25 20 27 D1 32 50 6B 70 90 FD B8 19 A1 C1 C2 E1 E2 F4 93 69 D2 F9 B0 B2 B6 F1 FC B7"),
        "D0 D1 01": name(0xD1, "TOUCH_PANEL_SETTING"), "D0 D2 01": name(0xD2, "MULTIPOINT_SETTING"), "D6 D1": "D7 D1 00 00", "D6 D2": "D7 D2 00 00",
        "E0 01": "E1 01 02", "50 00 01": sixBands, "52 00": "53 00 00", "56 00": "57 00 00 06 0A 0A 0A 0A 0A 0A", "22 00": "23 00 35 00", "12 02": "13 02 10",
        "66 17": "67 17 01 00 00 01 14", "F6 0C": "F7 0C 01 01", "FA 0C": "FB 0C 00 01", "E2 01": "E3 01 00", "E6 01": "E7 01 00", "66 30": "67 30 01",
        "26 05": "27 05 10 00", "F6 01": "F7 01 00",
    ], two: [
        "06 00": functions("41 50 F2 32 31 F8"), "36 02": devices(2, [("Mac", 1), ("Phone", 0), ("Tablet", 0)], playing: 1), "46 01": "47 01 00 01",
    ])

    static let wf1000xm5 = Capture(one: [
        "00 00": "01 00 03 00 30 18 00 00", "02 00": "03 00 0B 00", "04 02": text("05 02", "6.1.0"), "04 01": text("05 01", "WF-1000XM5"), "04 03": "05 03 30 03",
        "06 00": "07 00 2E 10 FF 12 FF 13 FF 14 FF 15 FF 16 FF 17 FF 23 FF 25 36 11 FF 27 FF 29 FF 2A FF 92 FF 50 11 6B 08 70 01 90 FF A1 12 C1 FF C2 FF E2 1B F1 38 FC 0D 93 FF F6 33 F9 41 D1 3B 94 FF 40 2E 42 3A 44 FF FF 2D 19 FF F3 26 E7 1A D2 20 FD 2B B6 1D B0 42 B2 43 B8 1F B7 15 34 3F F4 23 F5 24",
        "D0 D1 01": name(0xD1, "SIDETONE_SETTING"), "D0 D2 01": name(0xD2, "MULTIPOINT_SETTING"), "D6 D1": "D7 D1 00 01", "D6 D2": "D7 D2 00 00",
        "E0 01": "E1 01 02", "50 00 01": sixBands, "52 00": "53 00 00", "56 00": "57 00 A0 06 14 0B 0A 0D 09 0C", "12 02": "13 02 02",
        "22 09": "23 09 00 00 64 00 64 64", "22 0A": "23 0A 35 00 1E", "66 17": "67 17 01 00 01 00 14", "F6 0C": "F7 0C 01 01", "FA 0C": "FB 0C 00 00",
        "E2 01": "E3 01 00", "E6 01": "E7 01 01", "F6 0F": "F7 0F 01", "26 05": "27 05 10 00", "F6 01": "F7 01 00",
    ], two: [
        "06 00": "07 00 0B 42 3D 53 FF 54 FF F1 FF 60 FF 61 FF F2 FF 63 FF F8 30 32 04 31 FF",
        "36 02": devices(2, [("Computer", 1), ("Phone", 2), ("Tablet", 0)], playing: 1), "46 01": "47 01 00 01", "46 20": "47 20 00", "5A 03": "5B 03 FF 00",
    ])
}

@Suite struct Models {
    @Test func connectsToAWH1000XM5() throws {
        let (state, headset, unanswered) = Capture.wh1000xm5.connect()
        #expect(unanswered == [[0x20, 0x05], [0x5A, 0x00]], "only the two questions nobody published an answer to")
        #expect(state.model == "WH-1000XM5" && state.firmware == "2.5.1" && state.codec == "LDAC")
        #expect(state.battery == Battery(percent: 53, charging: false) && state.leftBattery == nil)
        #expect(state.noiseControl == NoiseControl(mode: .off, level: 20, focusOnVoice: true))
        #expect(state.equalizer == Equalizer(preset: 0, decibels: [0, 0, 0, 0, 0, 0]) && state.equalizerAvailable == true)
        #expect(state.equalizerLayout?.limit == 10 && state.equalizerLabels == ["Bass", "400", "1k", "2.5k", "6.3k", "16k"])
        #expect(state.equalizerLayout?.presets.map(\.name).prefix(3) == ["Off", "Bright", "Excited"])
        #expect(state.dsee == false && state.dseeName == "DSEE Extreme" && state.speakToChat == false && state.autoPause == true)
        #expect(state.noiseButton == .cancellingAmbientOff && state.autoOff?.current == .whenTakenOff && state.autoOffKind == .wearing)
        #expect(state.touchPanel == true && state.sidetone == nil && state.settingSlots == [.touchPanel: 0xD1], "D1 is the touch panel here")
        #expect(state.voiceGuidance == true && state.voiceGuidanceVolume == nil && state.listeningMode == nil)
        #expect(state.devices?.map(\.name) == ["Mac", "Phone", "Tablet"] && state.supportsDeviceSwitching)

        var results: [Bool] = []
        for slot in [0xD1, 0xD2] as [UInt8] {
            headset.link.send(.setGeneralSetting(slot, false)) { if case .success = $0 { results.append(true) } else { results.append(false) } }
            headset.deliver()
        }
        #expect(results == [true, false] && !headset.received.contains { $0.body.starts(with: [0xD8, 0xD2]) })
        #expect(Command.setNoiseControl(.init(mode: .ambient, level: 12, focusOnVoice: true), .standard).body == bytes("68 17 01 01 01 01 0C"))
        let layout = try #require(state.equalizerLayout)
        #expect(Command.setEqualizerCurve([10, 0, 0, 0, 0, -10], in: 0xA0, layout: layout)?.body == bytes("58 00 A0 06 14 0A 0A 0A 0A 00"))
    }

    @Test func connectsToAWF1000XM5() {
        let (state, _, unanswered) = Capture.wf1000xm5.connect()
        #expect(unanswered == [[0x20, 0x05]])
        #expect(state.battery == nil && state.leftBattery == nil, "0% means that earbud isn't connected")
        #expect(state.rightBattery == Battery(percent: 100, charging: false) && state.caseBattery == Battery(percent: 53, charging: false))
        #expect(state.noiseControl?.mode == .off && state.noiseKind == .standard)
        #expect(state.equalizer == Equalizer(preset: 0xA0, decibels: [10, 1, 0, 3, -1, 2]))
        #expect(state.sidetone == false && state.touchPanel == nil && state.headGestures == false)
        #expect(state.voiceGuidanceVolume == 0 && state.loudness == .notPlaying && state.loudnessKind == 3)
        #expect(state.devices?.map(\.isPlaying) == [true, false, false])
    }

    @Test func leavesUnfamiliarListeningModesAlone() {
        var state = HeadphoneState()
        state.apply(.one, bytes(Capture.functions("10 11 12 13 14 15 17 19 23 27 29 2A 32 50 90 A1 B2 B8 C1 D2 D3 E1 E2 EB E6 E8 E9 F3 FA FD")))
        #expect(state.backgroundMusicKind == nil && !state.supportsCinema && state.noiseKind == nil && state.autoOffKind == nil)
        #expect(!state.detailReads.contains { $0.body[0] == 0xE6 && $0.body[1] != 0x01 })
        state.apply(.one, bytes("D1 D3 01 01 17 54 41 50 5F 53 45 4E 53 49 54 49 56 49 54 59 5F 53 45 54 54 49 4E 47 00"))
        #expect(state.settingSlots.isEmpty)
    }

    @Test func readsSimplerModels() {
        var state = HeadphoneState()
        state.apply(.one, bytes(Capture.functions("12 21 22 24 50 67 D1")))
        state.apply(.two, bytes(Capture.functions("41 30 31")))
        #expect(state.batterySources == [.earbuds, .chargingCase] && state.noiseKind == .ambientOnly && state.autoOffKind == .timer && state.deviceList == .plain)
        #expect(state.detailReads.contains(.devices(.plain)) && state.detailReads.contains(.autoOff(.timer)))
        for reply in ["23 01 50 01 3C 00", "23 02 14 01", "67 22 01 01 01 0A", "21 04 05 00 01 02 03 11", "27 04 02 02", nameReply(0xD1, "MULTIPOINT_SETTING").map { String($0, radix: 16) }.joined(separator: " "), "D7 D1 00 00"] {
            state.apply(.one, bytes(reply))
        }
        state.apply(.two, bytes(Capture.devices(0, [("Mac", 1), ("Phone", 2)], playing: 2)))
        #expect(state.leftBattery == Battery(percent: 80, charging: true) && state.rightBattery == Battery(percent: 60, charging: false))
        #expect(state.caseBattery == Battery(percent: 20, charging: true))
        #expect(state.noiseControl == NoiseControl(mode: .ambient, level: 10, focusOnVoice: true))
        #expect(state.autoOffChoices == [.fiveMinutes, .thirtyMinutes, .oneHour, .threeHours, .never] && state.autoOff?.current == .oneHour)
        #expect(state.devices?.map(\.name) == ["Mac", "Phone"] && state.devices?.map(\.isPlaying) == [false, true])
        #expect(state.settingSlots.isEmpty && state.sidetone == nil && state.touchPanel == nil, "slot D1 is the two-device setting here")
        #expect(Command.setNoiseControl(.init(mode: .ambient, level: 7, focusOnVoice: false), .ambientOnly).body == bytes("68 22 01 01 00 07"))
        #expect(Command.setAutoOff(.init(current: .oneHour, lastTimer: .oneHour), .timer).body == bytes("28 04 02 02"))
        state.apply(.one, bytes("23 01 50 00 00 00"))
        #expect(state.rightBattery == nil, "taken out of reach")
    }

    @Test func keepsTheCurveWhenOnlyThePresetIsReported() {
        var state = HeadphoneState()
        state.apply(.one, bytes(Capture.sixBands))
        state.apply(.one, bytes("59 00 16 00"))
        #expect(state.equalizer == Equalizer(preset: 0x16, decibels: [0, 0, 0, 0, 0, 0]))
        let fixed = EqualizerLayout(bandCount: 6, limit: 10, presets: [.init(id: 0, name: "Off")])
        #expect(Command.setEqualizerCurve([0, 0, 0, 0, 0, 0], in: 0xA0, layout: fixed) == nil, "no Manual preset to write to")
    }

    @Test func labelsBandsByTheirFrequency() {
        var state = HeadphoneState()
        state.apply(.one, bytes("5B 00 05 01 01 90 01 03 E8 01 09 C4 01 18 9C 01 3E 80"))
        #expect(state.equalizerLabels == ["400", "1k", "2.5k", "6.3k", "16k"])
    }

    @Test func knowsWhichModelsItCanControl() {
        #expect(Model("WH-1000XM6").support == .tested && Model("WH-1000XM6").shape == .overEar)
        for name in ["WH-1000XM5", "WH-CH520", "WH-CH720N", "WH-ULT900N", "WF-1000XM5", "WF-C510", "LinkBuds S", "LinkBuds Clip"] { #expect(Model(name).support == .untested, "\(name)") }
        for name in ["WH-1000XM4", "wh-1000xm3", "WF-1000XM3"] { #expect(Model(name).support == .tooOld, "\(name)") }
        for name in ["SRS-XB100", "HT-AX7", "AirPods Pro", ""] { #expect(Model(name).support == .unknown, "\(name)") }
    }

    @Test func everySupportedModelHasItsOwnShape() {
        let names = ["WH-1000XM6", "WH-1000XM5", "WH-CH720N", "WH-CH520", "ULT WEAR", "WF-1000XM6", "WF-1000XM5", "WF-1000XM4", "WF-C700N", "WF-C510",
                     "LinkBuds S", "LinkBuds Open", "LinkBuds Clip"]
        #expect(Set(names.map { Model($0).shape }) == Set(Model.Shape.allCases) && names.count == Model.Shape.allCases.count)
        #expect(Model("wh-ch520").shape == .onEar && Model("linkbuds s").shape == .linkBudsS)
        #expect(Model("WH-XB910N").shape == .overEar && Model("WF-C500").shape == .earbuds && Model("LinkBuds").shape == .earbuds)
    }
}
