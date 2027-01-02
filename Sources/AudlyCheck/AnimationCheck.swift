import AppKit
import AudlyPanel
import HeadphoneControl
import SimulatedHeadphones
import SwiftUI

@MainActor
struct AnimationCheck {
    let controller: Controller
    let folder: URL
    let report: Report

    func run() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "headphones", accessibilityDescription: nil)
        controller.show(Sample.xm6.state, phase: .ready)
        let content = NSHostingController(rootView: PanelView(controller: controller, page: PanelPage()))
        content.sizingOptions = .preferredContentSize
        let popover = NSPopover()
        popover.contentViewController = content
        popover.behavior = .applicationDefined

        var passed = 0, total = 0
        func pause(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
        func check(_ name: String, _ ok: Bool, _ detail: String) {
            total += 1
            passed += ok ? 1 : 0
            report.add("\(ok ? "PASS" : "FAIL") \(name): \(detail)")
        }
        func find(_ view: NSView) -> HeadphoneSceneView? { view as? HeadphoneSceneView ?? view.subviews.lazy.compactMap(find).first }
        var model: HeadphoneSceneView? { find(content.view) }
        func save(_ name: String) {
            guard let image = model?.snapshot().tiffRepresentation, let bitmap = NSBitmapImageRep(data: image) else { return report.add("no picture \(name)") }
            try? bitmap.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("\(name).png"))
        }
        func cpu() -> Double {
            var usage = rusage()
            getrusage(RUSAGE_SELF, &usage)
            return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1e6
        }
        func open() { popover.show(relativeTo: item.button!.bounds, of: item.button!, preferredEdge: .minY) }
        func measure(_ seconds: Double) -> (frames: Int, cpu: Double, turned: Double) {
            let start = (model?.frames ?? 0, cpu(), model?.angle ?? 0)
            pause(seconds)
            return ((model?.frames ?? 0) - start.0, (cpu() - start.1) / seconds * 100, abs((model?.angle ?? 0) - start.2))
        }

        pause(1)
        open()
        for moment in ["turn-1", "turn-2", "turn-3", "turn-4"] {
            pause(0.2)
            report.add(String(format: "  %@ angle %.2f", moment, model?.angle ?? .nan))
            save(moment)
        }
        pause(1.2)
        let opened = measure(2)
        check("moves while open", opened.frames > 40 && opened.turned > 0.01, String(format: "%d frames in 2 s, turned %.3f, processor %.0f%%", opened.frames, opened.turned, opened.cpu))

        if let model {
            func mouse(_ type: CGEventType, _ delta: Int64) -> NSEvent {
                let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: .zero, mouseButton: .left)!
                event.setIntegerValueField(.mouseEventDeltaX, value: delta)
                return NSEvent(cgEvent: event)!
            }
            let before = model.angle
            model.mouseDown(with: mouse(.leftMouseDown, 0))
            for _ in 0..<15 { model.mouseDragged(with: mouse(.leftMouseDragged, 8)); pause(0.016) }
            let dragged = model.angle - before
            save("dragged")
            model.mouseUp(with: mouse(.leftMouseUp, 0))
            pause(3)
            let rest = (model.angle - before) / (2 * .pi)
            check("turns when dragged and settles", dragged > 1 && abs(rest - rest.rounded()) < 0.08, String(format: "turned %.2f, settled %.2f turns on", dragged, rest))
        }
        var quiet = Sample.xm6.state
        quiet.noiseControl?.mode = .off
        controller.show(quiet, phase: .ready)
        pause(0.3)
        report.add(String(format: "  processor without sound waves %.0f%%", measure(1.5).cpu))
        controller.show(Sample.xm6.state, phase: .ready, finish: .black)
        pause(0.4)
        check("changes colour while open", model?.finish == .black, "\(model.map { "\($0.finish)" } ?? "no model")")
        save("black")

        popover.close()
        pause(0.8)
        let closed = measure(2)
        check("stops when closed", closed.frames == 0 && closed.cpu < 1.5, String(format: "%d frames in 2 s, processor %.1f%%", closed.frames, closed.cpu))
        open()
        pause(0.15)
        let first = model?.angle ?? .nan
        pause(1.8)
        let last = model?.angle ?? .nan
        check("turns in again when reopened", last - first > 0.3, String(format: "from %.2f to %.2f", first, last))
        popover.close()
        report.finish("\(passed) of \(total) checks passed")
    }
}
