import Foundation

/// Decides when to warn that a window will run out before it resets.
///
/// Nothing is sent below the usage the user chose to be warned from.
/// Projections wobble, so every reading over a few minutes has to agree, and
/// each usage period is warned about at most once.
final class RunOutAlertTracker {
    private var firstHits: [String: Date] = [:]
    private var warnedPeriods: [String: Date] = [:]

    /// Time, not a number of readings: live refreshes can be a minute apart,
    /// too close together to confirm each other.
    private static let confirmationTime: TimeInterval = 4 * 60
    /// `resetsAt` jitters slightly between fetches; a new period is hours away.
    private static let samePeriodTolerance: TimeInterval = 5 * 60

    /// Call once per successful fetch.
    /// - Returns: the windows to warn about now.
    func windowsToWarn(in usage: ProviderUsage, now: Date = Date()) -> [UsageWindow] {
        usage.windows.filter { shouldWarn(about: $0, key: "\(usage.provider.rawValue)-\($0.id)", now: now) }
    }

    private func shouldWarn(about window: UsageWindow, key: String, now: Date) -> Bool {
        guard window.isRunOutWarning, window.pace?.runsOutAt != nil, let resetsAt = window.period.resetsAt else {
            firstHits[key] = nil
            return false
        }
        let firstHit = firstHits[key] ?? now
        firstHits[key] = firstHit
        // Not confirmed yet.
        guard now.timeIntervalSince(firstHit) >= Self.confirmationTime else { return false }

        if let warned = warnedPeriods[key],
           abs(warned.timeIntervalSince(resetsAt)) < Self.samePeriodTolerance {
            return false
        }
        warnedPeriods[key] = resetsAt
        return true
    }
}
