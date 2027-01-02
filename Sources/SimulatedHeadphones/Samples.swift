import HeadphoneLink

package struct Sample {
    package typealias Exchange = (table: Table, question: String, answer: [UInt8])

    package let exchanges: [Exchange]

    package var replies: [Message: [UInt8]] {
        Dictionary(exchanges.map { (Message($0.table, $0.question), $0.answer) }) { $1 }
    }

    package var state: HeadphoneState { HeadphoneState(replies: exchanges.map { ($0.table, $0.answer) }) }

    private init(_ one: [(String, [UInt8])], tableTwo: [(String, [UInt8])]) {
        exchanges = one.map { (.one, $0.0, $0.1) } + tableTwo.map { (.two, $0.0, $0.1) }
    }

    private static let greeting = ("00 00", bytes("01 00 03 00 30 32 00 00"))
    private static let introduction = ("02 00", bytes("03 00 03 00"))
    private static let sixBands = "51 00 06 15 0C 00 00 10 00 11 00 12 00 13 00 14 00 15 00 16 00 17 00 A0 00 A1 00 A2 00"

    package static func text(_ start: String, _ text: String) -> [UInt8] { bytes(start) + [UInt8(text.utf8.count)] + Array(text.utf8) }
    package static func name(_ slot: UInt8, _ name: String) -> [UInt8] { [0xD1, slot, 0, 1, UInt8(name.utf8.count)] + Array(name.utf8) + [0] }
    package static func functions(_ codes: String) -> [UInt8] {
        let codes = bytes(codes)
        return [0x07, 0x00, UInt8(codes.count)] + codes.flatMap { [$0, 0xFF] }
    }
    package static func devices(_ names: [(name: String, slot: UInt8)], playing: UInt8) -> [UInt8] {
        var reply: [UInt8] = [0x37, 0x02, UInt8(names.count)]
        for (index, device) in names.enumerated() {
            reply += Array("00:00:00:00:00:0\(index + 1)".utf8)
            reply += [device.slot, 0x6C, 0x01, 0x04, UInt8(device.name.utf8.count)]
            reply += Array(device.name.utf8)
        }
        return reply + [playing]
    }

    package static let xm6 = Sample([
        greeting, introduction, ("04 01", text("05 01", "WH-1000XM6")), ("04 02", text("05 02", "3.1.5")), ("04 03", bytes("05 03 30 03")),
        ("06 00", functions("57 6D E2 FC 25 EB E5 E6 20 12 F1 FF 69 D1 D3 19")),
        ("22 00", bytes("23 00 59 00")), ("12 02", bytes("13 02 02")), ("66 19", bytes("67 19 01 01 00 00 14 00 00")),
        ("50 00 01", bytes("51 04 0A 0D 09 00 00 30 00 31 00 32 00 33 00 20 00 A0 00 A1 00 A2 00")),
        ("5A 00", bytes("5B 00 0A 01 00 1F 01 00 3F 01 00 7D 01 00 FA 01 01 F4 01 03 E8 01 07 D0 01 0F A0 01 1F 40 01 3E 80")),
        ("52 04", bytes("53 04 00")), ("56 00", bytes("57 00 00 0A 06 06 06 06 06 06 06 06 06 06")),
        ("E0 01", bytes("E1 01 02")), ("E2 01", bytes("E3 01 00")), ("E6 01", bytes("E7 01 00")),
        ("E2 09", bytes("E3 09 00")), ("E6 09", bytes("E7 09 01 02")), ("E2 04", bytes("E3 04 00")), ("E6 04", bytes("E7 04 01")),
        ("F6 0C", bytes("F7 0C 01 01")), ("FA 0C", bytes("FB 0C 00 01")), ("20 05", bytes("21 05 02 10 11")), ("26 05", bytes("27 05 10 00")),
        ("F6 01", bytes("F7 01 00")), ("F6 0F", bytes("F7 0F 01")), ("66 30", bytes("67 30 02")),
        ("D0 D1 01", name(0xD1, "SIDETONE_SETTING")), ("D0 D3 01", name(0xD3, "TOUCH_PANEL_SETTING")),
        ("D6 D1", bytes("D7 D1 00 00")), ("D6 D3", bytes("D7 D3 00 00")),
    ], tableTwo: [
        ("06 00", functions("33 31 42 52")), ("36 02", devices([("MacBook", 2), ("iPhone", 0)], playing: 2)),
        ("46 01", bytes("47 01 00 01")), ("46 20", bytes("47 20 00")), ("5A 02", bytes("5B 02 FF 00")),
    ])

    package static let xm5 = Sample([
        greeting, introduction, ("04 01", text("05 01", "WH-1000XM5")), ("04 02", text("05 02", "2.5.1")), ("04 03", bytes("05 03 30 03")),
        ("06 00", functions("12 20 25 50 6B E2 FC F1 69 D1 D2")), ("22 00", bytes("23 00 35 00")), ("12 02", bytes("13 02 10")),
        ("66 17", bytes("67 17 01 01 01 01 0C")), ("50 00 01", bytes(sixBands)), ("52 00", bytes("53 00 00")),
        ("56 00", bytes("57 00 A0 06 0E 0C 0A 09 0B 0D")), ("E0 01", bytes("E1 01 02")), ("E2 01", bytes("E3 01 00")), ("E6 01", bytes("E7 01 01")),
        ("F6 0C", bytes("F7 0C 01 01")), ("FA 0C", bytes("FB 0C 00 01")), ("26 05", bytes("27 05 10 00")), ("F6 01", bytes("F7 01 00")),
        ("66 30", bytes("67 30 01")), ("D0 D1 01", name(0xD1, "TOUCH_PANEL_SETTING")), ("D0 D2 01", name(0xD2, "MULTIPOINT_SETTING")),
        ("D6 D1", bytes("D7 D1 00 00")),
    ], tableTwo: [
        ("06 00", functions("41 50 32 31")), ("36 02", devices([("MacBook", 2), ("iPhone", 0)], playing: 2)), ("46 01", bytes("47 01 00 01")),
    ])

    package static let earbuds = Sample([
        greeting, introduction, ("04 01", text("05 01", "WF-1000XM5")), ("04 02", text("05 02", "6.1.0")), ("04 03", bytes("05 03 30 03")),
        ("06 00", functions("12 25 29 2A 50 6B E2 FC F1 FF D1 D2")), ("22 09", bytes("23 09 5A 00 0C 00 64 64")), ("22 0A", bytes("23 0A 35 01 1E")),
        ("12 02", bytes("13 02 02")), ("66 17", bytes("67 17 01 01 00 00 14")), ("50 00 01", bytes(sixBands)), ("52 00", bytes("53 00 00")),
        ("56 00", bytes("57 00 16 06 11 0A 0A 0A 0A 0A")), ("E0 01", bytes("E1 01 02")), ("E2 01", bytes("E3 01 00")), ("E6 01", bytes("E7 01 00")),
        ("F6 0C", bytes("F7 0C 01 01")), ("FA 0C", bytes("FB 0C 00 01")), ("26 05", bytes("27 05 10 00")), ("F6 01", bytes("F7 01 00")),
        ("F6 0F", bytes("F7 0F 01")),
    ], tableTwo: [
        ("06 00", functions("42 53 32 31")), ("36 02", devices([("MacBook", 2), ("iPhone", 0)], playing: 2)),
    ])

    package static let simple = Sample([
        greeting, introduction, ("04 01", text("05 01", "WF-C510")), ("04 02", text("05 02", "1.0.0")), ("04 03", bytes("05 03 30 03")),
        ("06 00", functions("12 21 2A 24 50 67 D1")), ("22 01", bytes("23 01 00 00 48 00")), ("22 0A", bytes("23 0A 14 00 1E")),
        ("12 02", bytes("13 02 01")), ("66 22", bytes("67 22 01 01 01 0A")), ("50 00 01", bytes(sixBands)), ("52 00", bytes("53 00 00")),
        ("56 00", bytes("57 00 00 06 0A 0A 0A 0A 0A 0A")), ("20 04", bytes("21 04 05 00 01 02 03 11")), ("26 04", bytes("27 04 02 02")),
    ], tableTwo: [("06 00", functions("41 30 31"))])

    package static var tallest: HeadphoneState {
        var state = xm6.state
        state.noiseControl = NoiseControl(mode: .ambient, level: 12, focusOnVoice: true)
        state.backgroundMusic = true
        state.equalizerAvailable = false
        state.dseeAvailable = false
        state.devices = (1...3).map { PairedDevice(address: "\($0)", name: "Device \($0)", slot: $0, isPlaying: $0 == 1) }
        state.speakToChat = true
        state.loudness = .decibels(68)
        state.measuresLoudness = true
        return state
    }
}
