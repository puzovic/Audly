import AppKit
import AppUpdate
import AudlyPanel
import HeadphoneControl
import HeadphoneLink
import SimulatedHeadphones
import SwiftUI

@MainActor
struct Drawings {
    let controller: Controller
    let folder: URL
    let report: Report

    func run() {
        let xm5 = Sample.xm5.state, earbuds = Sample.earbuds.state, simple = Sample.simple.state
        let standard = Sample.xm6.state
        var onEar = xm5
        onEar.model = "WH-CH520"
        onEar.noiseControl = nil
        var ambient = standard
        ambient.noiseControl = NoiseControl(mode: .ambient, level: 12, focusOnVoice: true)
        ambient.equalizer = Equalizer(preset: 0xA0, decibels: [6, 4, 2, 0, -1, -3, 0, 2, 5, -6])
        ambient.devices?[1].slot = 1
        ambient.battery = Battery(percent: 12, charging: false)
        ambient.dsee = true
        var background = standard
        background.backgroundMusic = true
        background.equalizerAvailable = false
        background.dseeAvailable = false
        var automatic = ambient
        automatic.noiseControl?.autoAmbient = true
        var talking = standard
        talking.speakToChat = true
        talking.loudness = .decibels(68)
        talking.measuresLoudness = true
        var newer = standard
        newer.firmware = "9.9.9"
        var unmeasured = standard
        unmeasured.loudness = .notMeasured
        unmeasured.measuresLoudness = false

        let scenes: [(String, HeadphoneState, Controller.Phase, String?)] = [
            ("xm5", xm5, .ready, nil), ("settings-xm5", xm5, .ready, nil), ("earbuds", earbuds, .ready, nil), ("settings-earbuds", earbuds, .ready, nil),
            ("simple", simple, .ready, nil), ("settings-simple", simple, .ready, nil), ("on-ear", onEar, .ready, nil), ("nothing", HeadphoneState(), .notConnected, nil),
            ("older", xm5, .failed("The WH-1000XM4 uses Sony's older protocol, which Audly doesn't support."), nil),
            ("automatic", automatic, .ready, nil), ("settings", unmeasured, .ready, nil), ("settings-chat", talking, .ready, nil),
            ("standard", standard, .ready, nil), ("tallest", Sample.tallest, .ready, nil), ("settings-tallest", Sample.tallest, .ready, nil),
            ("other-firmware", newer, .ready, nil), ("ambient", ambient, .ready, "The headphones didn't accept that change."),
            ("background", background, .ready, nil), ("connecting", standard, .connecting, nil), ("missing", standard, .notConnected, nil),
            ("permission", standard, .permissionNeeded, nil),
            ("failed", standard, .failed("Couldn't connect. If Sony's app is open on your phone, close it: the headphones accept one controller at a time."), nil),
        ]
        let pictures = scenes.map { ($0.0, $0.1, $0.2, $0.3, Finish.silver) }
            + [("settings-idle", standard, Controller.Phase.ready, nil, Finish.silver)] + Finish.allCases.flatMap {
                [("finish-\($0.rawValue)", ambient, Controller.Phase.ready, nil, $0), ("buds-\($0.rawValue)", earbuds, Controller.Phase.ready, nil, $0)]
            } + [("WH-1000XM5", .silver), ("WH-CH720N", .pink), ("ULT WEAR", .silver), ("WF-1000XM4", .black), ("WF-1000XM6", .silver), ("WF-C700N", .blue), ("WF-C510", .sandstone),
                 ("LinkBuds S", .blue), ("LinkBuds Open", .silver), ("LinkBuds Clip", .sandstone)].map { (name: String, finish: Finish) in
                var state = name.hasPrefix("WH-") || name.hasPrefix("ULT") ? xm5 : earbuds
                state.model = name
                return ("model-\(name)", state, Controller.Phase.ready, nil, finish)
            }
        let updates: [String: Updater.Phase] = [
            "on-ear": .idle, "standard": .checking, "earbuds": .upToDate, "xm5": .available(Version("1.1.0")!), "simple": .downloading(0.42),
            "nothing": .installing, "ambient": .failed(.notInstalled), "missing": .failed(.offline), "failed": .failed(.wrongApp),
        ]
        for dark in [false, true] {
            for (name, state, phase, notice, finish) in pictures { autoreleasepool {
                controller.show(state, phase: phase, notice: notice, finish: finish)
                let page = PanelPage()
                let updater = Updater(current: Version("1.0.0")!, source: NoUpdates(), installer: NoUpdates(), page: URL(string: "https://github.com"), phase: updates[name] ?? .idle)
                page.showsSettings = name.hasPrefix("settings")
                if name.hasSuffix("tallest") { page.availableHeight = 700 }
                let view = NSHostingView(rootView: PanelView(controller: controller, page: page, updater: updater).environment(\.drawsStill, true).background(Color(nsColor: .windowBackgroundColor)))
                view.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                view.frame.size = view.fittingSize
                let window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
                window.appearance = view.appearance
                window.contentView = view
                view.layoutSubtreeIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.15))
                guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
                view.cacheDisplay(in: view.bounds, to: bitmap)
                let file = folder.appendingPathComponent("\(name)-\(dark ? "dark" : "light").png")
                try? bitmap.representation(using: .png, properties: [:])?.write(to: file)
                window.contentView = nil
            } }
        }
        report.finish("drawn")
    }
}

private struct NoUpdates: ReleaseSource, Installer {
    func latest() async throws -> Release { throw UpdateError.offline }
    func download(_ release: Release, progress: @escaping @Sendable (Double) -> Void) async throws -> URL { throw UpdateError.offline }
    func checkPlace() throws {}
    func install(_ image: URL, version: Version) async throws {}
    func restart() {}
}
