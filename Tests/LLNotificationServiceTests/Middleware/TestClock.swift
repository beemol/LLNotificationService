import Foundation

public final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var currentTime: Date

    init(now: Date) {
        self.currentTime = now
    }

    func now() -> Date {
        lock.lock()
        defer { lock.unlock() }

        return currentTime
    }

    func advance(by interval: TimeInterval) {
        lock.lock()
        defer { lock.unlock() }

        currentTime.addTimeInterval(interval)
    }
}
