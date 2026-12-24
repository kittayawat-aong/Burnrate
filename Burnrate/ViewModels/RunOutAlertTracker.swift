import Foundation

/// Decides when to warn that a window will run out before it resets.
///
/// Nothing is sent below the usage the user chose to be warned from.
/// Projections wobble, so a warning needs two readings in a row that agree,
/// and each usage period is warned about at most once.
final class RunOutAlertTracker {
    private var consecutiveHits: [String: Int] = [:]
    private var warnedPeriods: [String: Date] = [:]

    private static let requiredHits = 2
    /// `resetsAt` jitters slightly between fetches; a new period is hours away.
    private static let samePeriodTolerance: TimeInterval = 5 * 60

    /// Call once per successful fetch.
    /// - Returns: the windows to warn about now.
    func windowsToWarn(in usage: ProviderUsage) -> [UsageWindow] {
        usage.windows.filter { shouldWarn(about: $0, key: "\(usage.provider.rawValue)-\($0.id)") }
    }

    private func shouldWarn(about window: UsageWindow, key: String) -> Bool {
        guard window.isRunOutWarning, window.pace?.runsOutAt != nil, let resetsAt = window.period.resetsAt else {
            consecutiveHits[key] = 0
            return false
        }
        let hits = (consecutiveHits[key] ?? 0) + 1
        consecutiveHits[key] = hits
        guard hits >= Self.requiredHits else { return false }

        if let warned = warnedPeriods[key],
           abs(warned.timeIntervalSince(resetsAt)) < Self.samePeriodTolerance {
            return false
        }
        warnedPeriods[key] = resetsAt
        return true
    }
}
