import HeadphoneControl

package final class SimulatedSchedule: Schedule {
    package private(set) var now = 0.0
    private var queue: [(time: Double, order: Int, action: @MainActor () -> Void)] = []
    private var order = 0

    package init() {}

    @discardableResult
    package func after(_ seconds: Double, _ action: @escaping @MainActor () -> Void) -> Appointment {
        order += 1
        let id = order
        queue.append((now + seconds, id, action))
        return Appointment { [weak self] in self?.queue.removeAll { $0.order == id } }
    }

    package func advance(_ seconds: Double) {
        let end = now + seconds
        while let next = queue.filter({ $0.time <= end }).min(by: { ($0.time, $0.order) < ($1.time, $1.order) }) {
            queue.removeAll { $0.order == next.order }
            now = max(now, next.time)
            next.action()
        }
        now = end
    }

    @discardableResult
    package func advance(upTo seconds: Double, until isDone: () -> Bool) -> Bool {
        let end = now + seconds
        while !isDone(), now < end { advance(0.01) }
        return isDone()
    }
}
