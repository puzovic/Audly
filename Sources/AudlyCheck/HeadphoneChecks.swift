import AppKit
import HeadphoneControl
import HeadphoneLink

@MainActor
final class HeadphoneChecks {
    private let mode: Mode
    private let controller: Controller
    private let report: Report
    private let started = Date()

    init(mode: Mode, controller: Controller, report: Report) {
        self.mode = mode
        self.controller = controller
        self.report = report
    }

    func run() {
        if mode == .reconnect { return testReconnect(pauses: [0, 0.3, 2, 6, 0.3, 2], worked: 0, total: 6) }
        controller.log = { [report] in report.add($0) }
        controller.followsLoudness = mode == .watchLoudness || mode == .loudness
        controller.connect()
        waitUntilReady(deadline: Date().addingTimeInterval(60))
    }

    private func after(_ seconds: Double, _ action: @escaping @MainActor () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { MainActor.assumeIsolated { action() } }
    }

    private func finish(_ result: String) {
        if mode == .report || mode == .watchLoudness {
            let state = controller.state
            report.add(summary(state) + " loudness=\(state.loudness.map { "\($0)" } ?? "-")")
            if let model = controller.model { report.add("\(model.name), \(model.support), \(model.shape), battery \(batteries(state))") }
        }
        controller.disconnect()
        report.finish(result)
    }

    private func waitUntilReady(deadline: Date) {
        switch controller.phase {
        case .ready:
            report.add(String(format: "connected and read in %.1f s", Date().timeIntervalSince(started)))
            switch mode {
            case .report: finish("ready")
            case .watchLoudness: after(14) { self.finish("watched") }
            case .loudness: waitForLoudness(deadline: Date().addingTimeInterval(20))
            default: testChanges()
            }
        case .failed, .permissionNeeded, .notConnected: finish("\(controller.phase)")
        case .idle, .connecting:
            if Date() > deadline { return finish("timed out") }
            after(0.1) { self.waitUntilReady(deadline: deadline) }
        }
    }

    private func waitForLoudness(deadline: Date) {
        guard controller.state.measuresLoudness == nil, Date() < deadline else { return testChanges() }
        after(0.1) { self.waitForLoudness(deadline: deadline) }
    }

    private func testReconnect(pauses: [Double], worked: Int, total: Int) {
        guard let pause = pauses.first else { return finish("\(worked) of \(total) connections worked") }
        controller.log = { [report] in if $0.hasPrefix("open") || $0.hasPrefix("connection") { report.add("  " + $0) } }
        after(pause) { [self] in
            let start = Date()
            controller.connect()
            @MainActor func check() {
                let time = Date().timeIntervalSince(start)
                if controller.phase == .connecting, time < 15 { return after(0.05) { check() } }
                let ok = controller.phase == .ready
                report.add(String(format: "%@ after a %.1f s pause: %.2f s", ok ? "PASS" : "FAIL", pause, time) + (ok ? "" : " \(controller.phase)"))
                controller.disconnect()
                testReconnect(pauses: Array(pauses.dropFirst()), worked: worked + (ok ? 1 : 0), total: total)
            }
            check()
        }
    }

    private typealias Step = (name: String, run: (Controller, @escaping (Bool) -> Void) -> Void)

    private func testChanges() {
        let before = controller.state
        report.add("BEFORE \(summary(before))")
        let steps: [Step]
        switch mode {
        case .settings: steps = settingsSteps(before)
        case .touchPanel: steps = settingsSteps(before).filter { $0.name.contains("touch panel") }
        case .loudness: steps = loudnessSteps(before)
        default: steps = soundSteps(before) + settingsSteps(before) + deviceSteps(before)
        }
        runStep(steps, passed: 0, total: steps.count, before: before)
    }

    private func soundSteps(_ before: HeadphoneState) -> [Step] {
        var steps: [Step] = []
        if let original = before.noiseControl {
            if before.noiseKind != .ambientOnly {
                steps.append(("noise cancelling", { $0.setNoiseControl(.init(mode: .noiseCancelling, level: 15, focusOnVoice: false), completion: $1) }))
            }
            steps += [
                ("ambient level 5", { $0.setNoiseControl(.init(mode: .ambient, level: 5, focusOnVoice: false), completion: $1) }),
                ("ambient level 15, voices", { $0.setNoiseControl(.init(mode: .ambient, level: 15, focusOnVoice: true), completion: $1) }),
                ("noise control off", { $0.setNoiseControl(.init(mode: .off, level: 15, focusOnVoice: false), completion: $1) }),
                ("restore ambient level", { controller, done in
                    var ambient = original
                    ambient.mode = .ambient
                    controller.setNoiseControl(ambient, completion: done)
                }),
                ("restore noise control", { $0.setNoiseControl(original, completion: $1) }),
            ]
        }
        if let dsee = before.dsee {
            steps += [("DSEE \(!dsee)", { $0.setDSEE(!dsee, completion: $1) }), ("restore DSEE", { $0.setDSEE(dsee, completion: $1) })]
        }
        if let equalizer = before.equalizer, let layout = before.equalizerLayout {
            if let other = layout.presets.first(where: { $0.id != equalizer.preset && $0.id != 0 && !layout.keepsCurve(in: $0.id) }) {
                steps.append(("EQ \(other.name)", { $0.setEqualizerPreset(other.id, completion: $1) }))
            }
            for slot in layout.presets.filter({ layout.keepsCurve(in: $0.id) }).prefix(2) { steps += curveSteps(slot, layout) }
            steps.append(("restore EQ preset", { $0.setEqualizerPreset(equalizer.preset, completion: $1) }))
        }
        if let mode = before.listeningMode {
            let otherRoom: Room = before.room == .myRoom ? .cafe : .myRoom
            if before.backgroundMusicKind != nil {
                steps += [
                    ("Background Music", { $0.setListeningMode(.backgroundMusic, room: otherRoom, completion: $1) }),
                    ("Background Music, original room", { $0.setListeningMode(.backgroundMusic, room: before.room, completion: $1) }),
                ]
            }
            if before.supportsCinema { steps.append(("Cinema", { $0.setListeningMode(.cinema, completion: $1) })) }
            steps.append(("restore listening mode", { $0.setListeningMode(mode, room: before.room, completion: $1) }))
        }
        return steps
    }

    private func curveSteps(_ slot: EqualizerPreset, _ layout: EqualizerLayout) -> [Step] {
        var original: [Int]?
        return [
            ("EQ \(slot.name), remember its curve", { controller, done in
                controller.setEqualizerPreset(slot.id) { ok in
                    original = ok ? controller.state.equalizer?.decibels : nil
                    done(ok)
                }
            }),
            ("EQ \(slot.name), test curve", { controller, done in
                guard original != nil else { return done(false) }
                controller.setEqualizerCurve((0..<layout.bandCount).map { [3, 2, 1, 0, -1, -6][$0 % 6] }) { done($0 && controller.state.equalizer?.preset == slot.id) }
            }),
            ("restore \(slot.name)", { controller, done in
                guard let original else { return done(false) }
                controller.setEqualizerCurve(original, completion: done)
            }),
        ]
    }

    private func settingsSteps(_ before: HeadphoneState) -> [Step] {
        var steps: [Step] = []
        if let original = before.noiseControl, before.noiseKind == .adaptive {
            func automatic(_ sensitivity: UInt8) -> NoiseControl {
                NoiseControl(mode: .ambient, level: original.level, focusOnVoice: original.focusOnVoice, autoAmbient: true, sensitivity: sensitivity)
            }
            var ambient = original
            ambient.mode = .ambient
            steps += [("automatic ambient, high", { $0.setNoiseControl(automatic(1), completion: $1) }),
                      ("automatic ambient, low", { $0.setNoiseControl(automatic(2), completion: $1) }),
                      ("restore ambient", { $0.setNoiseControl(ambient, completion: $1) }),
                      ("restore noise control", { $0.setNoiseControl(original, completion: $1) })]
        }
        if let speak = before.speakToChat {
            steps.append(("Speak-to-Chat on", { $0.setSpeakToChat(true, completion: $1) }))
            if let details = before.speakToChatDetails {
                steps += [("Speak-to-Chat high, long", { $0.setSpeakToChatDetails(.init(sensitivity: .high, duration: .long), completion: $1) }),
                          ("Speak-to-Chat low, until tapped", { $0.setSpeakToChatDetails(.init(sensitivity: .low, duration: .untilTapped), completion: $1) }),
                          ("restore Speak-to-Chat details", { $0.setSpeakToChatDetails(details, completion: $1) })]
            }
            steps += [("Speak-to-Chat off", { $0.setSpeakToChat(false, completion: $1) }),
                      ("restore Speak-to-Chat", { $0.setSpeakToChat(speak, completion: $1) })]
        }
        func flip(_ name: String, _ value: Bool?, _ set: @escaping (Controller, Bool, @escaping (Bool) -> Void) -> Void) {
            guard let value else { return report.add("SKIP \(name): not reported") }
            steps += [("\(name) \(!value)", { set($0, !value, $1) }), ("restore \(name)", { set($0, value, $1) })]
        }
        flip("pause when taken off", before.autoPause) { $0.setAutoPause($1, completion: $2) }
        flip("touch panel", before.touchPanel) { $0.setTouchPanel($1, completion: $2) }
        flip("head gestures", before.headGestures) { $0.setHeadGestures($1, completion: $2) }
        flip("hear yourself", before.sidetone) { $0.setSidetone($1, completion: $2) }
        if let button = before.noiseButton {
            steps += NoiseButton.allCases.filter { $0 != button }.map { choice in ("noise button \(choice)", { $0.setNoiseButton(choice, completion: $1) }) }
            steps.append(("restore noise button", { $0.setNoiseButton(button, completion: $1) }))
        }
        if let volume = before.voiceGuidanceVolume {
            steps += [("guidance volume", { $0.setVoiceGuidanceVolume(volume == -1 ? -2 : -1, completion: $1) }),
                      ("restore guidance volume", { $0.setVoiceGuidanceVolume(volume, completion: $1) })]
        }
        flip("voice guidance", before.voiceGuidance) { $0.setVoiceGuidance($1, completion: $2) }
        if let autoOff = before.autoOff {
            let other: AutoOff.Choice = autoOff.current != .never ? .never : (before.autoOffKind == .timer ? .oneHour : .whenTakenOff)
            steps += [("auto off \(other)", { $0.setAutoOff(autoOff.choosing(other), completion: $1) }),
                      ("restore auto off", { $0.setAutoOff(autoOff, completion: $1) })]
        }
        return steps
    }

    private func loudnessSteps(_ before: HeadphoneState) -> [Step] {
        guard let original = before.measuresLoudness else { report.add("SKIP loudness: only reported while music plays"); return [] }
        func level(_ controller: Controller, tries: Int, done: @escaping (Bool) -> Void) {
            if case .decibels(let level) = controller.state.loudness { report.add("  \(level) dB"); return done(true) }
            guard tries > 0 else { report.add("  \(controller.state.loudness as Any)"); return done(false) }
            after(0.5) { level(controller, tries: tries - 1, done: done) }
        }
        var steps: [Step] = [("measure loudness on", { $0.setMeasuresLoudness(true, completion: $1) }),
                             ("shows a level", { level($0, tries: 30, done: $1) }),
                             ("measure loudness off", { $0.setMeasuresLoudness(false, completion: $1) })]
        if original { steps.append(("measure loudness on again", { $0.setMeasuresLoudness(true, completion: $1) })) }
        return steps
    }

    private func deviceSteps(_ before: HeadphoneState) -> [Step] {
        if mode == .devices, let devices = before.devices, let playing = devices.first(where: \.isPlaying),
           let other = devices.first(where: { $0.isConnected && !$0.isPlaying }) {
            return [("switch device", { $0.play(from: other, completion: $1) }), ("switch back", { $0.play(from: playing, completion: $1) })]
        }
        report.add("SKIP device switching: not requested, or only one device is connected")
        return []
    }

    private func runStep(_ steps: [Step], passed: Int, total: Int, before: HeadphoneState) {
        guard let step = steps.first else {
            let after = controller.state
            report.add("AFTER  \(summary(after))")
            let same = summary(after) == summary(before)
            return finish("\(passed) of \(total) steps confirmed, settings \(same ? "are back as they were" : "DIFFER from before")")
        }
        guard controller.phase == .ready else { return finish("stopped before \"\(step.name)\": \(controller.phase)") }
        step.run(controller) { [self] ok in
            report.add("\(ok ? "PASS" : "FAIL") \(step.name)\(controller.notice.map { " (\($0))" } ?? "")")
            after(0.3) {
                self.runStep(Array(steps.dropFirst()), passed: passed + (ok ? 1 : 0), total: total, before: before)
            }
        }
    }

    private func summary(_ s: HeadphoneState) -> String {
        var parts: [String] = []
        if let n = s.noiseControl { parts.append("noise=\(n.mode.rawValue)/\(n.level)/voice \(n.focusOnVoice)/auto \(n.autoAmbient)/\(n.sensitivity)") }
        if let e = s.equalizer { parts.append("eq=\(e.preset)\(e.decibels)") }
        parts.append("\(s.dseeName ?? "dsee")=\(s.dsee as Any) mode=\(s.listeningMode as Any) room=\(s.room)")
        parts.append("speak=\(s.speakToChat as Any) autoOff=\(s.autoOff.map { "\($0.current)/\($0.lastTimer)" } ?? "-")")
        parts.append("chat=\(s.speakToChatDetails.map { "\($0.sensitivity)/\($0.duration)" } ?? "-") button=\(s.noiseButton.map { "\($0)" } ?? "-")")
        let switches: [(String, Bool?)] = [("pause", s.autoPause), ("touch", s.touchPanel), ("gestures", s.headGestures),
                                           ("sidetone", s.sidetone), ("guidance", s.voiceGuidance), ("measuresLoudness", s.measuresLoudness)]
        parts += switches.map { "\($0)=\($1.map(String.init) ?? "-")" }
        parts.append("guidanceVolume=\(s.voiceGuidanceVolume.map(String.init) ?? "-")")
        parts.append("playing=\(s.devices?.firstIndex(where: \.isPlaying) as Any)")
        return parts.joined(separator: " ")
    }

    private func batteries(_ s: HeadphoneState) -> String {
        [("", s.battery), ("left ", s.leftBattery), ("right ", s.rightBattery), ("case ", s.caseBattery)]
            .compactMap { name, battery in battery.map { "\(name)\($0.percent)%\($0.charging ? " charging" : "")" } }.joined(separator: ", ")
    }
}
