import HeadphoneLink

extension Controller {
    package func setNoiseControl(_ value: NoiseControl, completion: Completion? = nil) {
        guard let kind = state.noiseKind else { completion?(false); return }
        change(.noise, preview: { $0.noiseControl = value }, write: [.setNoiseControl(value, kind)], read: [.noiseControl(kind)], isDone: { state in
            guard let now = state.noiseControl, now.mode == value.mode else { return false }
            guard value.mode == .ambient else { return true }
            guard now.focusOnVoice == value.focusOnVoice, now.autoAmbient == value.autoAmbient else { return false }
            return value.autoAmbient ? now.sensitivity == value.sensitivity : now.level == value.level
        }, completion)
    }

    package func setEqualizerPreset(_ preset: UInt8, completion: Completion? = nil) {
        change(.equalizer, preview: { $0.equalizer?.preset = preset }, write: [.setEqualizerPreset(preset)], read: [.equalizer],
               isDone: { $0.equalizer?.preset == preset }, completion)
    }

    package func setEqualizerCurve(_ decibels: [Int], completion: Completion? = nil) {
        guard let layout = state.equalizerLayout, let selected = shown.equalizer?.preset, let slot = layout.slotForCurve(selected: selected),
              let command = Command.setEqualizerCurve(decibels, in: slot, layout: layout) else { completion?(false); return }
        let wanted = Equalizer(preset: slot, decibels: decibels)
        change(.equalizer, preview: { $0.equalizer = wanted }, write: [command], read: [.equalizer], isDone: { $0.equalizer == wanted }, completion)
    }

    package func setDSEE(_ on: Bool, completion: Completion? = nil) {
        set(.dsee, \.dsee, to: on, .setDSEE(on), .dsee, completion)
    }

    package func setAutoPause(_ on: Bool, completion: Completion? = nil) {
        set(.autoPause, \.autoPause, to: on, .setAutoPause(on), .autoPause, completion)
    }

    package func setHeadGestures(_ on: Bool, completion: Completion? = nil) {
        set(.headGestures, \.headGestures, to: on, .setHeadGestures(on), .headGestures, completion)
    }

    package func setNoiseButton(_ value: NoiseButton, completion: Completion? = nil) {
        set(.noiseButton, \.noiseButton, to: value, .setNoiseButton(value), .noiseButton, completion)
    }

    package func setSidetone(_ on: Bool, completion: Completion? = nil) {
        guard let slot = state.settingSlots[.sidetone] else { completion?(false); return }
        set(.sidetone, \.sidetone, to: on, .setGeneralSetting(slot, on), .generalSetting(slot), completion)
    }

    package func setVoiceGuidance(_ on: Bool, completion: Completion? = nil) {
        set(.voiceGuidance, \.voiceGuidance, to: on, .setVoiceGuidance(on), .voiceGuidance, completion)
    }

    package func setVoiceGuidanceVolume(_ volume: Int, completion: Completion? = nil) {
        set(.voiceGuidanceVolume, \.voiceGuidanceVolume, to: volume, .setVoiceGuidanceVolume(volume), .voiceGuidanceVolume, completion)
    }

    package func setSpeakToChat(_ on: Bool, completion: Completion? = nil) {
        set(.speakToChat, \.speakToChat, to: on, .setSpeakToChat(on), .speakToChat, completion)
    }

    package func setSpeakToChatDetails(_ value: SpeakToChatDetails, completion: Completion? = nil) {
        set(.speakToChatDetails, \.speakToChatDetails, to: value, .setSpeakToChatDetails(value), .speakToChatDetails, completion)
    }

    package func setAutoOff(_ value: AutoOff, completion: Completion? = nil) {
        guard let kind = state.autoOffKind else { completion?(false); return }
        change(.autoOff, preview: { $0.autoOff = value }, write: [.setAutoOff(value, kind)], read: [.autoOff(kind)],
               isDone: { $0.autoOff?.current == value.current }, completion)
    }

    package func setMeasuresLoudness(_ on: Bool, completion: Completion? = nil) {
        guard state.measuresLoudness != nil, let kind = state.loudnessKind else { completion?(false); return }
        make(Change(feature: .loudness, preview: { $0.measuresLoudness = on }, work: { [weak self] done in
            self?.connection.ask([.setMeasuresLoudness(on, kind)]) { _ in
                self?.changes.later(0.6) { self?.connection.ask([.loudness(kind)]) { _ in done(nil) } }
            }
        }, check: [.loudness(kind)], isDone: { $0.measuresLoudness == on }, completion: completion))
    }

    package func play(from device: PairedDevice, completion: Completion? = nil) {
        guard device.isConnected, let list = state.deviceList, let command = Command.playFrom(address: device.address) else { completion?(false); return }
        make(Change(feature: .devices, preview: { state in
            state.devices = state.devices?.map {
                var copy = $0
                copy.isPlaying = $0.address == device.address
                return copy
            }
        }, work: { [weak self] done in
            self?.connection.ask([command]) { _ in
                self?.changes.later(1.5) { self?.connection.ask([.devices(list)]) { _ in done(nil) } }
            }
        }, check: [.devices(list)], isDone: { $0.devices?.first { $0.isPlaying }?.address == device.address }, completion: completion))
    }

    private func set<Value: Equatable>(
        _ feature: Feature, _ setting: WritableKeyPath<HeadphoneState, Value?>, to value: Value,
        _ write: Command, _ read: Command, _ completion: Completion?
    ) {
        guard state[keyPath: setting] != nil else { completion?(false); return }
        change(feature, preview: { $0[keyPath: setting] = value }, write: [write], read: [read], isDone: { $0[keyPath: setting] == value }, completion)
    }

    private func change(
        _ feature: Feature, preview: @escaping (inout HeadphoneState) -> Void, write: [Command], read: [Command],
        isDone: @escaping (HeadphoneState) -> Bool, _ completion: Completion?
    ) {
        make(Change(feature: feature, preview: preview, work: { [weak self] done in
            self?.connection.ask(write + read) { _ in done(nil) }
        }, check: read, isDone: isDone, completion: completion))
    }

    private func make(_ change: Change) {
        guard connection.phase == .ready else { change.completion?(false); return }
        changes.make(change)
    }
}

extension Controller {
    private static let modeUnavailable = "The headphones say that mode isn't available right now. Voice Control or a call can block it."

    package func setListeningMode(_ mode: ListeningMode, room: Room? = nil, completion: Completion? = nil) {
        let room = room ?? shown.room
        let old = (mode: state.listeningMode ?? .standard, room: state.room)
        make(Change(feature: .listening, preview: {
            $0.backgroundMusic = mode == .backgroundMusic
            $0.cinema = mode == .cinema
            $0.room = room
        }, work: { [weak self] in
            self?.switchListening(to: mode, room: room, done: $0)
        }, check: listeningReads, isDone: {
            $0.listeningMode == mode && (mode != .backgroundMusic || $0.room == room)
        }, undo: { [weak self] done in
            guard let self, state.listeningMode != old.mode, isAvailable(old.mode) else { return done() }
            connection.ask(turnOn(old.mode, old.room) + listeningReads) { _ in done() }
        }, completion: completion))
    }

    private func switchListening(to mode: ListeningMode, room: Room, done: @escaping (String?) -> Void) {
        var first: [Command] = []
        if let kind = state.backgroundMusicKind {
            if state.backgroundMusic == true, mode != .backgroundMusic { first.append(.setBackgroundMusic(false, room: state.room, kind: kind)) }
            first.append(.backgroundMusicAvailable(kind))
        }
        if state.supportsCinema {
            if state.cinema == true, mode != .cinema { first.append(.setCinema(false)) }
            first.append(.cinemaAvailable)
        }
        connection.state.backgroundMusicAvailable = nil
        connection.state.cinemaAvailable = nil
        connection.ask(first) { [weak self] _ in
            guard let self else { return }
            let isAvailable = isAvailable(mode)
            connection.ask((isAvailable ? turnOn(mode, room) : []) + listeningReads) { _ in done(isAvailable ? nil : Self.modeUnavailable) }
        }
    }

    private func isAvailable(_ mode: ListeningMode) -> Bool {
        switch mode {
        case .standard: return true
        case .backgroundMusic: return state.backgroundMusicAvailable == true
        case .cinema: return state.cinemaAvailable == true
        }
    }

    private func turnOn(_ mode: ListeningMode, _ room: Room) -> [Command] {
        switch mode {
        case .standard: return []
        case .backgroundMusic: return state.backgroundMusicKind.map { [.setBackgroundMusic(true, room: room, kind: $0)] } ?? []
        case .cinema: return state.supportsCinema ? [.setCinema(true)] : []
        }
    }

    private var listeningReads: [Command] {
        var reads: [Command] = []
        if let kind = state.backgroundMusicKind { reads.append(.backgroundMusic(kind)) }
        if state.supportsCinema { reads.append(.cinema) }
        if state.supportsEqualizer { reads.append(.equalizerAvailable(new: state.hasNewEqualizer)) }
        if state.supportsDSEE { reads.append(.dseeAvailable) }
        return reads
    }
}

extension Controller {
    private static let needsReconnect = "The headphones would have to disconnect to change this, so it was left as it is."

    package func setTouchPanel(_ on: Bool, completion: Completion? = nil) {
        guard state.touchPanel != nil, let slot = state.settingSlots[.touchPanel] else { completion?(false); return }
        make(Change(feature: .touchPanel, preview: { $0.touchPanel = on }, work: { [weak self] in
            self?.switchTouchPanel(on, slot, done: $0)
        }, check: [.generalSetting(slot)], isDone: { $0.touchPanel == on }, completion: completion))
    }

    private func switchTouchPanel(_ on: Bool, _ slot: UInt8, done: @escaping (String?) -> Void) {
        connection.state.caution = nil
        connection.ask([.answerQuestions(true), .setGeneralSetting(slot, on)]) { [weak self] _ in
            guard let self else { return }
            waitForCaution(until: schedule.now + 1.5, unless: { $0.touchPanel == on }) { [weak self] caution in
                let answers = (caution.map { [Command.answer($0)] } ?? []) + [.answerQuestions(false)]
                self?.connection.ask(answers) { _ in
                    self?.changes.later(0.4) {
                        self?.connection.ask([.generalSetting(slot)]) { _ in done(caution?.isAcceptable == false ? Self.needsReconnect : nil) }
                    }
                }
            }
        }
    }

    private func waitForCaution(until deadline: Double, unless isDone: @escaping (HeadphoneState) -> Bool, then: @escaping (Caution?) -> Void) {
        if state.caution != nil || isDone(state) || schedule.now > deadline { return then(state.caution) }
        changes.later(0.05) { [weak self] in self?.waitForCaution(until: deadline, unless: isDone, then: then) }
    }
}
