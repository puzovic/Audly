import Foundation

@MainActor
package protocol Schedule: AnyObject {
    var now: Double { get }
    @discardableResult func after(_ seconds: Double, _ action: @escaping @MainActor () -> Void) -> Appointment
}

@MainActor
package final class Appointment {
    private var onCancel: (() -> Void)?

    package init(onCancel: @escaping () -> Void) { self.onCancel = onCancel }

    package func cancel() {
        onCancel?()
        onCancel = nil
    }
}

package final class MainSchedule: Schedule {
    package init() {}

    package var now: Double { ProcessInfo.processInfo.systemUptime }

    @discardableResult
    package func after(_ seconds: Double, _ action: @escaping @MainActor () -> Void) -> Appointment {
        let timer = Timer(timeInterval: seconds, repeats: false) { _ in MainActor.assumeIsolated { action() } }
        RunLoop.main.add(timer, forMode: .common)
        return Appointment { timer.invalidate() }
    }
}
