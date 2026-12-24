import Foundation

/// Compares how much of a usage window is used with how much of its time has
/// passed, and projects where usage will be when the window resets.
struct UsagePace {
    enum Verdict: Equatable {
        /// The limit is already used up.
        case limitReached
        /// Too little of the window had passed for a projection to mean anything.
        case tooEarly
        /// At the current rate the limit is hit before the window resets.
        case runsOut(Date)
        /// Lasts until the reset, but only just.
        case tight(projected: Double)
        case onPace(projected: Double)
        case plentyLeft(projected: Double)
    }

    let verdict: Verdict
    /// 0–1 share of the window that has passed by now.
    let elapsedFraction: Double

    /// Early in a window a few percent of usage projects to wild numbers, so
    /// no projection is made until this share of the window has passed.
    private static let minimumElapsedFraction = 0.1
    private static let tightProjection = 90.0
    private static let plentyProjection = 50.0

    /// - Parameter measuredAt: when `period` was fetched. The rate is based on
    ///   this moment, not `now`, so a stale reading isn't mistaken for slow usage.
    /// - Returns: nil when the window's length or reset time is unknown, or
    ///   when the window has already reset since it was measured.
    init?(period: UsagePeriod, measuredAt: Date, now: Date = Date()) {
        guard let resetsAt = period.resetsAt,
              let duration = period.duration,
              duration > 0,
              resetsAt > now else { return nil }

        let start = resetsAt.addingTimeInterval(-duration)
        elapsedFraction = min(max(now.timeIntervalSince(start) / duration, 0), 1)

        let measuredElapsed = measuredAt.timeIntervalSince(start)
        verdict = Self.verdict(
            used: period.utilization,
            measuredElapsed: measuredElapsed,
            duration: duration,
            start: start
        )
    }

    private static func verdict(
        used: Double,
        measuredElapsed: TimeInterval,
        duration: TimeInterval,
        start: Date
    ) -> Verdict {
        if used >= 100 { return .limitReached }

        let measuredFraction = measuredElapsed / duration
        guard measuredFraction >= minimumElapsedFraction else { return .tooEarly }

        let projected = used / measuredFraction
        if projected > 100 {
            let timeToFull = measuredElapsed * 100 / used
            return .runsOut(start.addingTimeInterval(timeToFull))
        }
        if projected >= tightProjection { return .tight(projected: projected) }
        if projected >= plentyProjection { return .onPace(projected: projected) }
        return .plentyLeft(projected: projected)
    }

    var runsOutAt: Date? {
        guard case .runsOut(let date) = verdict else { return nil }
        return date
    }

    /// True when the limit is used up, or will be before the window resets.
    var endsEarly: Bool {
        switch verdict {
        case .limitReached, .runsOut: return true
        case .tooEarly, .tight, .onPace, .plentyLeft: return false
        }
    }
}
