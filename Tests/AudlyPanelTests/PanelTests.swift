import AppKit
import HeadphoneControl
import HeadphoneLink
import SceneKit
import SimulatedHeadphones
import SwiftUI
import Testing
@testable import AudlyPanel

@MainActor
@Suite struct Panel {
    private let controller = Controller(bluetooth: SimulatedBluetooth(), schedule: SimulatedSchedule(), memory: SimulatedMemory())

    private func height(_ state: HeadphoneState, _ phase: Controller.Phase = .ready, settings: Bool = false, available: CGFloat = .infinity) -> CGFloat {
        let page = PanelPage()
        page.showsSettings = settings
        page.availableHeight = available
        controller.show(state, phase: phase, notice: nil)
        return NSHostingView(rootView: PanelView(controller: controller, page: page).environment(\.drawsStill, true)).fittingSize.height
    }

    @Test(arguments: [false, true]) func fitsOnSmallScreens(settings: Bool) {
        let full = height(Sample.tallest, settings: settings)
        #expect(full > 650, "the tallest panel is \(full) points")
        for available in [600, 700, 845] as [CGFloat] {
            #expect(height(Sample.tallest, settings: settings, available: available) == min(full, available))
        }
    }

    @Test func isOnlyAsTallAsNeeded() {
        let simple = height(Sample.simple.state)
        #expect(simple < height(Sample.tallest) && height(Sample.simple.state, available: 845) == simple)
        #expect(height(HeadphoneState(), .connecting) < 260)
        #expect(height(HeadphoneState(), .failed("Couldn't connect.")) > height(HeadphoneState(), .connecting) + 60)
    }

    @Test func followsLoudnessOnlyOnItsOpenPage() {
        let page = PanelPage()
        var shown: [Bool] = []
        let watching = page.showsLoudness.sink { shown.append($0) }
        page.showsSettings = true
        NotificationCenter.default.post(name: NSPopover.willShowNotification, object: nil)
        page.showsSettings = false
        page.showsSettings = true
        NotificationCenter.default.post(name: NSPopover.didCloseNotification, object: nil)
        #expect(shown == [false, true, false, true, false])
        _ = watching
    }

    @Test(arguments: [Float(1), -1]) func solidsAreClosedAndFaceOutward(side: Float) throws {
        let solid = Solid.ball(SIMD3(0.2, 0, 0), 0.6).joined(.rod(from: SIMD3(0.2, 0, 0), 0.4, to: SIMD3(-0.7, 0.3, 0), 0.2), blend: 0.2)
        let geometry = try #require(solid.node(side: side, HeadphoneModel.hollow()).geometry)
        func corners(_ kind: SCNGeometrySource.Semantic) throws -> [SIMD3<Float>] {
            let source = try #require(geometry.sources(for: kind).first)
            return (0..<source.vectorCount).map { i in
                let numbers = (0..<3).map { k in
                    let at = source.dataOffset + i * source.dataStride + k * source.bytesPerComponent
                    return source.data.withUnsafeBytes { source.bytesPerComponent == 4 ? $0.loadUnaligned(fromByteOffset: at, as: Float.self) : Float($0.loadUnaligned(fromByteOffset: at, as: Double.self)) }
                }
                return SIMD3(numbers[0], numbers[1], numbers[2])
            }
        }
        let points = try corners(.vertex), normals = try corners(.normal)
        #expect(points.allSatisfy { abs(solid.distance($0 * SIMD3(side, 1, 1))) < 0.002 })
        let element = try #require(geometry.elements.first)
        let order = element.data.withUnsafeBytes { bytes in
            (0..<element.primitiveCount * 3).map { i in
                element.bytesPerIndex == 2 ? Int(bytes.loadUnaligned(fromByteOffset: i * 2, as: UInt16.self)) : Int(bytes.loadUnaligned(fromByteOffset: i * 4, as: UInt32.self))
            }
        }
        var edges: [SIMD2<Int>: Int] = [:], inward = 0
        for t in stride(from: 0, to: order.count, by: 3) {
            let (a, b, c) = (order[t], order[t + 1], order[t + 2])
            for (from, to) in [(a, b), (b, c), (c, a)] { edges[SIMD2(min(from, to), max(from, to)), default: 0] += from < to ? 1 : -1 }
            if simd_dot(simd_cross(points[b] - points[a], points[c] - points[a]), normals[a]) < 0 { inward += 1 }
        }
        #expect(points.count > 1000 && edges.values.allSatisfy { $0 == 0 }, "every edge joins two triangles")
        #expect(inward == 0, "\(inward) triangles face inward")
    }

    @Test(arguments: Model.Shape.allCases) func modelsFitTheirPicture(shape: Model.Shape) {
        let stage = HeadphoneScene(finish: .black, shape: shape)
        stage.turntable.eulerAngles.y = 0
        var points: [SIMD4<Float>] = []
        stage.turntable.enumerateHierarchy { node, _ in
            guard let source = node.geometry?.sources(for: .vertex).first else { return }
            for i in Swift.stride(from: 0, to: source.vectorCount, by: 5) {
                let start = source.dataOffset + i * source.dataStride, size = source.bytesPerComponent
                let numbers = (0..<3).map { k in
                    source.data.withUnsafeBytes { bytes in
                        size == 4 ? bytes.loadUnaligned(fromByteOffset: start + k * size, as: Float.self)
                            : Float(bytes.loadUnaligned(fromByteOffset: start + k * size, as: Double.self))
                    }
                }
                points.append(node.simdWorldTransform * SIMD4(numbers[0], numbers[1], numbers[2], 1))
            }
        }
        #expect(points.count > 1000)
        let edge = tan(Float(stage.camera.camera!.fieldOfView) / 2 * .pi / 180)
        var widest: Float = 0, tallest: Float = 0
        for turn in 0..<16 {
            let spin = simd_float4x4(simd_quatf(angle: Float(turn) / 16 * 2 * .pi, axis: SIMD3(0, 1, 0)))
            let view = stage.camera.simdWorldTransform.inverse * spin
            for point in points {
                let seen = view * point
                widest = max(widest, abs(seen.x / seen.z) / (edge * 190 / 178))
                tallest = max(tallest, abs(seen.y / seen.z) / edge)
            }
        }
        #expect(widest > 0.4 && widest < 1 && tallest > 0.4 && tallest < 1, "it fills \(widest) of the width and \(tallest) of the height")
    }

    @Test func closingWhileTurningTheModelLetsGo() {
        let view = HeadphoneSceneView(finish: .silver, shape: .overEar)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 200), styleMask: .borderless, backing: .buffered, defer: true)
        window.contentView = view
        view.isOpen = true
        func mouse(_ type: CGEventType, _ delta: Int64) -> NSEvent {
            let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: .zero, mouseButton: .left)!
            event.setIntegerValueField(.mouseEventDeltaX, value: delta)
            return NSEvent(cgEvent: event)!
        }
        view.mouseDown(with: mouse(.leftMouseDown, 0))
        #expect(view.isTurning)
        view.isOpen = false
        #expect(!view.isTurning)
        view.isOpen = true
        view.mouseDown(with: mouse(.leftMouseDown, 0))
        view.mouseUp(with: mouse(.leftMouseUp, 0))
        #expect(!view.isTurning)
    }
}
