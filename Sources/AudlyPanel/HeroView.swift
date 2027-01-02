import HeadphoneControl
import HeadphoneLink
import SceneKit
import SwiftUI

struct HeroView: View {
    let phase: Controller.Phase
    let state: HeadphoneState
    let model: Model?
    let finish: Finish?
    let isOpen: Bool

    static let height: CGFloat = 178
    private static let modelWidth: CGFloat = 190

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.drawsStill) private var drawsStill

    private var isReady: Bool { phase == .ready }
    private var isConnecting: Bool { phase == .connecting || phase == .idle }

    var body: some View {
        ZStack(alignment: .topLeading) {
            stage
            if isReady, let mode = state.noiseControl?.mode {
                SoundWaves(mode: mode, centre: CGPoint(x: PanelView.width - Self.modelWidth / 2 - 4, y: Self.height * 0.56), still: drawsStill || !isOpen)
            }
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                picture.frame(width: Self.modelWidth, height: Self.height)
            }
            .padding(.trailing, 4)
            .accessibilityHidden(true)
            labels.padding(16)
        }
        .frame(width: PanelView.width, height: Self.height)
        .clipped()
    }

    private var stage: some View {
        let look = finish?.look
        let base = Color(nsColor: (colorScheme == .dark ? look?.darkStage : look?.lightStage) ?? .windowBackgroundColor)
        return ZStack {
            base
            LinearGradient(colors: [.white.opacity(colorScheme == .dark ? 0.05 : 0.35), .black.opacity(colorScheme == .dark ? 0.28 : 0.07)],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [.white.opacity(colorScheme == .dark ? (finish == .black || finish == .blue ? 0.32 : 0.2) : 0.5), .clear],
                           center: UnitPoint(x: 0.7, y: 0.45), startRadius: 4, endRadius: 130)
        }
    }

    @ViewBuilder private var picture: some View {
        if let finish {
            let shape = model?.shape ?? .overEar
            ZStack {
                RadialGradient(colors: [.black.opacity(colorScheme == .dark ? 0.55 : 0.3), .clear], center: .center, startRadius: 0, endRadius: 72)
                    .frame(width: 144, height: 144).scaleEffect(x: 1, y: 0.13).offset(y: Self.height / 2 - 17)
                if drawsStill {
                    Image(nsImage: HeadphoneScene(finish: finish, shape: shape).picture(size: CGSize(width: Self.modelWidth * 2, height: Self.height * 2)))
                        .resizable()
                } else {
                    HeadphoneModelView(finish: finish, shape: shape, moves: isReady || isConnecting, isOpen: isOpen)
                }
            }
            .opacity(isReady || isConnecting ? 1 : 0.4)
            .animation(.easeInOut(duration: 0.4), value: isReady)
        }
    }

    private var labels: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(model?.name ?? "Sony headphones").font(.system(size: 22, weight: .semibold))
                .lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: 165, alignment: .leading)
            if isReady {
                if let codec = state.codec { Text("Codec: \(codec)").font(.callout).foregroundStyle(.secondary) }
            } else if isConnecting {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text("Connecting…").font(.callout).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            if isReady {
                batteries.padding(.bottom, 5)
                if let firmware = state.firmware { Text("Firmware: \(firmware)").font(.callout).foregroundStyle(.secondary) }
            }
        }
    }

    @ViewBuilder private var batteries: some View {
        if let battery = state.battery {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text("\(battery.percent)%").font(.system(size: 28, weight: .medium, design: .rounded)).monospacedDigit()
                Image(systemName: Self.symbol(battery)).font(.system(size: 15))
                    .foregroundStyle(battery.isLow ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
            }
            .accessibilityElement()
            .accessibilityLabel(battery.spoken("Battery"))
        } else if state.leftBattery != nil || state.rightBattery != nil || state.caseBattery != nil {
            HStack(spacing: 12) {
                small("Left", state.leftBattery)
                small("Right", state.rightBattery)
                small("Case", state.caseBattery)
            }
        }
    }

    private func small(_ name: String, _ battery: Battery?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 2) {
                Text(name)
                if battery?.charging == true { Image(systemName: "bolt.fill").imageScale(.small) }
            }
            .font(.caption).foregroundStyle(.secondary)
            Text(battery.map { "\($0.percent)%" } ?? "–").font(.system(size: 17, weight: .medium, design: .rounded)).monospacedDigit()
                .foregroundStyle(battery?.isLow == true ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
        }
        .fixedSize()
        .accessibilityElement()
        .accessibilityLabel(battery?.spoken(name) ?? "\(name) not connected")
    }

    private static func symbol(_ battery: Battery) -> String {
        if battery.charging { return "battery.100percent.bolt" }
        switch battery.percent {
        case 88...: return "battery.100percent"
        case 63...: return "battery.75percent"
        case 38...: return "battery.50percent"
        case 13...: return "battery.25percent"
        default: return "battery.0percent"
        }
    }
}

private extension Battery {
    var isLow: Bool { percent <= 15 && !charging }
    func spoken(_ name: String) -> String { "\(name) \(percent) percent\(charging ? ", charging" : "")" }
}

private struct SoundWaves: View {
    let mode: NoiseControl.Mode
    let centre: CGPoint
    let still: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if mode != .off {
            TimelineView(.animation(minimumInterval: 1 / 20, paused: still || reduceMotion)) { timeline in
                Canvas { context, _ in
                    let time = still || reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
                    let count = 4
                    for i in 0..<count {
                        let progress = (time / 7 + Double(i) / Double(count) + 0.1).truncatingRemainder(dividingBy: 1)
                        let radius = 185 - progress * 135
                        let appear = min(progress / 0.2, 1)
                        let end = mode == .ambient ? 0.97 : 0.58
                        let strength = appear * max(0, min((end - progress) / 0.3, 1))
                        let circle = Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
                        context.stroke(circle, with: .color(.primary.opacity(0.16 * strength)), lineWidth: 1.5)
                    }
                }
            }
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0.3), .init(color: .black, location: 0.55)], startPoint: .leading, endPoint: .trailing))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

private struct HeadphoneModelView: NSViewRepresentable {
    let finish: Finish
    let shape: Model.Shape
    let moves: Bool
    let isOpen: Bool

    func makeNSView(context: Context) -> HeadphoneSceneView { HeadphoneSceneView(finish: finish, shape: shape) }

    func updateNSView(_ view: HeadphoneSceneView, context: Context) {
        view.finish = finish
        view.shape = shape
        view.moves = moves
        view.isOpen = isOpen
    }
}

package final class HeadphoneSceneView: SCNView {
    package var finish: Finish { didSet { if finish != oldValue { load() } } }
    var shape: Model.Shape { didSet { if shape != oldValue { load() } } }
    var moves = true
    var isOpen = false { didSet { if isOpen != oldValue { restart() } } }

    private var stage: HeadphoneScene
    private var link: CADisplayLink?
    private var lastTick: CFTimeInterval?
    private var clock = 0.0
    private var entrance = 0.0
    private var spin = 0.0
    private var speed = 0.0
    private var target = 0.0
    private(set) var isTurning = false
    package private(set) var frames = 0
    package var angle: Double { Double(stage.turntable.eulerAngles.y) }

    init(finish: Finish, shape: Model.Shape) {
        self.finish = finish
        self.shape = shape
        stage = HeadphoneScene(finish: finish, shape: shape)
        super.init(frame: .zero, options: nil)
        backgroundColor = .clear
        antialiasingMode = .multisampling4X
        show()
    }

    @available(*, unavailable) package required init?(coder: NSCoder) { fatalError("not used") }

    private func load() {
        stage = HeadphoneScene(finish: finish, shape: shape)
        show()
    }

    private func show() {
        scene = stage.scene
        pointOfView = stage.camera
        place()
    }

    private var staysStill: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    package override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        restart()
    }

    private func restart() {
        link?.invalidate()
        link = nil
        letGo()
        guard window != nil, isOpen else { return }
        entrance = staysStill ? 1 : 0
        (clock, spin, speed, target, lastTick) = (0, 0, 0, 0, nil)
        place()
        let link = displayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func tick(_ link: CADisplayLink) {
        let step = min(link.timestamp - (lastTick ?? link.timestamp), 0.05)
        lastTick = link.timestamp
        frames += 1
        entrance = min(entrance + step / 1.2, 1)
        if moves, !staysStill { clock += step }
        if !isTurning {
            speed += (18 * (target - spin) - 6.5 * speed) * step
            spin += speed * step
        }
        place()
        let busy = entrance < 1 || isTurning || abs(speed) > 0.05 || abs(target - spin) > 0.02
        let rate: Float = busy ? 60 : 30
        if link.preferredFrameRateRange.preferred != rate {
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: rate, preferred: rate)
        }
    }

    private func place() {
        let arrived = 1 - pow(1 - entrance, 4)
        stage.turntable.eulerAngles.y = HeadphoneScene.restAngle + CGFloat(spin + 0.2 * sin(clock * 0.7) - 1.9 * (1 - arrived))
        stage.turntable.position.y = CGFloat(0.045 * sin(clock * 1.1))
        alphaValue = CGFloat(min(entrance * 4, 1))
    }

    package override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    package override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }

    package override func mouseDown(with event: NSEvent) {
        guard !isTurning else { return }
        isTurning = true
        speed = 0
        NSCursor.closedHand.push()
    }

    package override func mouseDragged(with event: NSEvent) {
        guard isTurning else { return }
        let turn = Double(event.deltaX) * 0.013
        spin += turn
        speed = speed * 0.7 + turn * 60 * 0.3
    }

    package override func mouseUp(with event: NSEvent) {
        guard isTurning else { return }
        letGo()
        target = ((spin + speed * 0.25) / (2 * .pi)).rounded() * 2 * .pi
    }

    private func letGo() {
        guard isTurning else { return }
        isTurning = false
        NSCursor.pop()
    }
}

private struct DrawsStillKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    package var drawsStill: Bool {
        get { self[DrawsStillKey.self] }
        set { self[DrawsStillKey.self] = newValue }
    }
}
