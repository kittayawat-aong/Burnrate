import Foundation

/// Decides how soon an extra Claude fetch may run, so following Claude Code
/// closely never turns into flooding the usage endpoint.
struct LiveRefreshPolicy {
    /// Shortest time between two fetches.
    static let baseInterval: TimeInterval = 60

    private(set) var interval = LiveRefreshPolicy.baseInterval
    private(set) var lastFetch: Date?
    private(set) var blockedUntil: Date?

    mutating func fetchStarted(at date: Date = Date()) {
        lastFetch = date
    }

    /// Waits out the server's limit, then stays slower until Burnrate restarts.
    /// - Parameter slowest: the regular interval; going slower than that is pointless.
    mutating func wasRateLimited(until date: Date, slowest: TimeInterval) {
        blockedUntil = date
        interval = max(Self.baseInterval, min(interval * 2, slowest))
    }

    /// Seconds to wait before the next extra fetch, 0 when it may run now.
    func delay(now: Date = Date()) -> TimeInterval {
        let afterLastFetch = lastFetch.map { $0.addingTimeInterval(interval) } ?? now
        let earliest = max(afterLastFetch, blockedUntil ?? now)
        return max(0, earliest.timeIntervalSince(now))
    }
}
