import AppKit
import AppUpdate
import AudlyPanel
import Combine
import CoreBluetooth
import HeadphoneControl
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let controller = Controller(bluetooth: SystemBluetooth(), schedule: MainSchedule(), memory: SavedMemory())
    private let page = PanelPage()
    private let updater = Updater(app: .main)
    private let popover = NSPopover()
    private var statusItem: NSStatusItem?
    private var stopSignal: DispatchSourceSignal?
    private var clicksElsewhere: Any?
    private var closedByClick = Date.distantPast
    private var loudnessPage: AnyCancellable?

    private static let arrow = 16.0

    func applicationDidFinishLaunching(_ notification: Notification) {
        signal(SIGTERM, SIG_IGN)
        stopSignal = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        stopSignal?.setEventHandler { NSApp.terminate(nil) }
        stopSignal?.resume()

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "headphones", accessibilityDescription: "Audly")
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
        statusItem = item

        let content = NSHostingController(rootView: PanelView(controller: controller, page: page, updater: updater))
        content.sizingOptions = .preferredContentSize
        popover.contentViewController = content
        popover.behavior = .transient
        popover.delegate = self
        loudnessPage = page.showsLoudness.sink { [controller] in controller.followsLoudness = $0 }

        let event = NSAppleEventManager.shared().currentAppleEvent
        let atLogin = event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        if !atLogin { showPanelOnceIconIsPlaced(attempts: 30) }
    }

    private func showPanelOnceIconIsPlaced(attempts: Int) {
        if let window = statusItem?.button?.window, let screen = window.screen,
           window.frame.width > 0, window.frame.minY > screen.frame.maxY - 60 {
            return showPanel()
        }
        guard attempts > 0 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.showPanelOnceIconIsPlaced(attempts: attempts - 1) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return false
    }

    @objc private func togglePanel() {
        guard Date().timeIntervalSince(closedByClick) > 0.3 else { return }
        popover.isShown ? popover.performClose(nil) : showPanel()
    }

    private func showPanel() {
        guard let button = statusItem?.button, !popover.isShown else { return }
        if let screen = button.window?.screen { page.availableHeight = screen.visibleFrame.height - Self.arrow }
        controller.panelOpened()
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        clicksElsewhere = clicksElsewhere ?? NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            self?.closeAfterClickElsewhere()
        }
    }

    private func closeAfterClickElsewhere() {
        guard popover.isShown, CBCentralManager.authorization != .notDetermined else { return }
        if let icon = statusItem?.button?.window?.frame, icon.contains(NSEvent.mouseLocation) { return }
        closedByClick = Date()
        popover.close()
    }

    func popoverDidClose(_ notification: Notification) {
        clicksElsewhere.map(NSEvent.removeMonitor)
        clicksElsewhere = nil
        page.showsSettings = false
        controller.panelClosed()
        updater?.panelClosed()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        popover.close()
        controller.disconnect()
        guard controller.isClosing else { return .terminateNow }
        waitForClose(until: Date().addingTimeInterval(1))
        return .terminateLater
    }

    private func waitForClose(until deadline: Date) {
        if !controller.isClosing || Date() > deadline { return NSApp.reply(toApplicationShouldTerminate: true) }
        let timer = Timer(timeInterval: 0.05, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.waitForClose(until: deadline) }
        }
        RunLoop.main.add(timer, forMode: .common)
    }
}
