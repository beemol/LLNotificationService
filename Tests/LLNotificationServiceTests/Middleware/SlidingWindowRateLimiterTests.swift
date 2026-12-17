
import Foundation
import Testing
@testable import LLNotificationService

@Test
func allowsFirstFiveRequests() async {
    let limiter = SlidingWindowRateLimiter()

    for _ in 0..<5 {
        let allowed = await limiter.allowRequest(for: "client-1")
        #expect(allowed)
    }
}

@Test
func rejectsSixthRequest() async {
    let limiter = SlidingWindowRateLimiter()

    for _ in 0..<5 {
        _ = await limiter.allowRequest(for: "client-1")
    }

    let allowed = await limiter.allowRequest(for: "client-1")

    #expect(!allowed)
}

@Test
func allowsRequestsAfterWindowExpires() async {
    let clock = TestClock(
        now: Date(timeIntervalSince1970: 1_000)
    )

    let limiter = SlidingWindowRateLimiter(
        limit: 5,
        window: 60,
        now: clock.now
    )

    // Fill the rate limit.
    for _ in 0..<5 {
        let allowed = await limiter.allowRequest(for: "client-1")
        #expect(allowed)
    }

    // Sixth request must be rejected.
    let rejected = await limiter.allowRequest(for: "client-1")
    #expect(!rejected)

    // Advance time by 61 seconds.
    clock.advance(by: 61)

    // A new request should now be accepted.
    let allowed = await limiter.allowRequest(for: "client-1")
    #expect(allowed)
}

@Test
func allowsOnlyFiveConcurrentRequests() async {
    let limiter = SlidingWindowRateLimiter()

    let results = await withTaskGroup(of: Bool.self) { group in
        for _ in 0..<10 {
            group.addTask {
                await limiter.allowRequest(for: "client-1")
            }
        }

        var results: [Bool] = []

        for await result in group {
            results.append(result)
        }

        return results
    }

    #expect(results.filter { $0 }.count == 5)
    #expect(results.filter { !$0 }.count == 5)
}
