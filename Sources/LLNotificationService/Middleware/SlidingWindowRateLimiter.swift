import Foundation

struct VaultRateLimitConfiguration {
    let limit: Int
    let window: TimeInterval

    static let production = Self(limit: 5, window: 60)
    static let testing = Self(limit: 100, window: 60)
}

actor SlidingWindowRateLimiter {
    private let limit: Int
    private let window: TimeInterval
    private let now: @Sendable () -> Date

    private var requests: [String: [Date]] = [:]

    init(
        limit: Int = 5,
        window: TimeInterval = 60,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.limit = limit
        self.window = window
        self.now = now
    }

    func allowRequest(for clientID: String) -> Bool {
        let currentTime = now()
        let cutoff = currentTime.addingTimeInterval(-window)

        var timestamps = requests[clientID, default: []]
        timestamps.removeAll { $0 <= cutoff }

        guard timestamps.count < limit else {
            requests[clientID] = timestamps
            return false
        }

        timestamps.append(currentTime)
        requests[clientID] = timestamps

        return true
    }

    func checkRequest(for clientID: String) -> TimeInterval? {
        let currentTime = now()
        let cutoff = currentTime.addingTimeInterval(-window)
    
        var timestamps = requests[clientID, default: []]
        timestamps.removeAll { $0 <= cutoff }
    
        guard timestamps.count < limit else {
            requests[clientID] = timestamps
    
            guard let oldest = timestamps.first else {
                return nil
            }
    
            return oldest.addingTimeInterval(window)
                .timeIntervalSince(currentTime)
        }
    
        timestamps.append(currentTime)
        requests[clientID] = timestamps
    
        return nil
    }
}
