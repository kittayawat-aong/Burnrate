import Foundation

/// One usage window, ready to display.
struct UsageWindow: Identifiable {
    let id: String
    let title: String
    let period: UsagePeriod
    let pace: UsagePace?
    /// "1,440 of 12,000 credits", for plans that report credits.
    let credits: String?
    /// Percent used from which the user wants to be warned.
    let warningThreshold: Double

    /// True when the UI should switch to its alarm color.
    var isAlarming: Bool { period.utilization >= warningThreshold }

    /// The limit is used up, or will be before the window resets.
    var endsEarly: Bool { pace?.endsEarly ?? (period.utilization >= 100) }

    /// Whether the projection itself is a warning. Usage can be high and still
    /// last until the reset, and early projections are too shaky to warn about.
    var isRunOutWarning: Bool { isAlarming && endsEarly }

    /// "of 5 hours", shown under the gauge's percentage.
    var spanText: String {
        guard let duration = period.duration else { return "used" }
        let hours = Int((duration / 3600).rounded())
        if hours < 48 { return "of \(hours) hours" }
        let days = hours / 24
        return (28...31).contains(days) ? "of this month" : "of \(days) days"
    }

    /// "7d" or "5h", for the menu bar.
    var shortSpan: String? {
        guard let duration = period.duration else { return nil }
        let hours = Int((duration / 3600).rounded())
        return hours < 48 ? "\(hours)h" : "\(hours / 24)d"
    }
}

/// Everything the popover and menu bar show about one AI. Building it in one
/// place keeps the views free of per-provider branches.
struct ProviderUsage {
    let provider: MenuBarProvider
    /// The first window is the headline (short) one; the rest are longer.
    let windows: [UsageWindow]
    let lastUpdated: Date?
    let errorMessage: String?
    let needsSignIn: Bool
    let accountRows: [(label: String, value: String)]
    let tokens: TokenUsageLine?

    var headline: UsageWindow? { windows.first }
    var longerWindows: ArraySlice<UsageWindow> { windows.dropFirst() }
    /// Values are on screen, but the latest attempt to refresh them failed.
    var isStale: Bool { headline != nil && errorMessage != nil }
}

/// A one-line token total, with the breakdown for its tooltip.
struct TokenUsageLine {
    let title: String
    let total: Int
    let breakdown: [(label: String, value: Int)]
}

extension UsageViewModel {
    func usage(for provider: MenuBarProvider) -> ProviderUsage {
        switch provider {
        case .claude: return claudeUsage
        case .codex: return codexUsage
        case .glm: return glmUsage
        }
    }

    private var claudeUsage: ProviderUsage {
        // Simulated values are "measured" now, whatever the last fetch was.
        let measuredAt = AppSettings.shared.debugSimulate ? Date() : lastUpdated

        var windows: [UsageWindow] = []
        if let session = effectiveSession {
            windows.append(Self.window(id: "session", title: "5 hours", period: session, measuredAt: measuredAt))
        }
        if let weekly = effectiveWeekly {
            windows.append(Self.window(id: "weekly", title: "Weekly", period: weekly, measuredAt: measuredAt))
        }
        for scoped in scopedLimits {
            windows.append(Self.window(
                id: "scoped-\(scoped.id)",
                title: Self.title(for: scoped),
                period: scoped.period,
                measuredAt: lastUpdated
            ))
        }

        return ProviderUsage(
            provider: .claude,
            windows: windows,
            lastUpdated: lastUpdated,
            errorMessage: errorMessage,
            needsSignIn: isSignInRequired,
            accountRows: account?.displayRows ?? [],
            tokens: claudeTokens
        )
    }

    private var claudeTokens: TokenUsageLine? {
        guard let tokenSummary, tokenSummary.total > 0 else { return nil }
        return TokenUsageLine(
            title: "Tokens today",
            total: tokenSummary.total,
            breakdown: [
                ("Input", tokenSummary.input),
                ("Output", tokenSummary.output),
                ("Cache write", tokenSummary.cacheCreation),
                ("Cache read", tokenSummary.cacheRead)
            ]
        )
    }

    private var codexUsage: ProviderUsage {
        // The main "codex" bucket's primary window is the headline, even when
        // another bucket sorts before it.
        let headline = codexLimits.first { $0.id.hasPrefix("codex-0-") } ?? codexLimits.first
        let others = codexLimits.filter { $0.id != headline?.id }
        let ordered = [headline].compactMap { $0 } + others

        return ProviderUsage(
            provider: .codex,
            windows: ordered.map {
                Self.window(id: $0.id, title: Self.shortTitle($0.label), period: $0.period, measuredAt: codexLastUpdated)
            },
            lastUpdated: codexLastUpdated,
            errorMessage: codexErrorMessage,
            needsSignIn: false,
            accountRows: codexAccount?.displayRows ?? [],
            tokens: nil
        )
    }

    private var glmUsage: ProviderUsage {
        ProviderUsage(
            provider: .glm,
            windows: glmLimits.map {
                Self.window(
                    id: $0.id,
                    title: Self.shortTitle($0.label),
                    period: $0.period,
                    measuredAt: glmLastUpdated,
                    credits: $0.creditsText
                )
            },
            lastUpdated: glmLastUpdated,
            errorMessage: glmErrorMessage,
            needsSignIn: false,
            accountRows: glmPlan.map { [("Plan", $0.capitalized)] } ?? [],
            tokens: glmTokens
        )
    }

    private var glmTokens: TokenUsageLine? {
        guard glmTotalTokens > 0 else { return nil }
        return TokenUsageLine(
            title: "Tokens, last 24 hours",
            total: glmTotalTokens,
            breakdown: glmModels.map { ($0.name, $0.tokens) }
        )
    }

    private static func window(
        id: String,
        title: String,
        period: UsagePeriod,
        measuredAt: Date?,
        credits: String? = nil
    ) -> UsageWindow {
        let pace = measuredAt.flatMap { UsagePace(period: period, measuredAt: $0) }
        return UsageWindow(
            id: id,
            title: title,
            period: period,
            pace: pace,
            credits: credits,
            warningThreshold: AppSettings.shared.notifyThreshold
        )
    }

    /// "Fable, weekly". The window is left out when the API doesn't name it.
    private static func title(for scoped: ScopedUsage) -> String {
        guard let group = scoped.group else { return scoped.label }
        return "\(scoped.label), \(group)"
    }

    /// Drops the "(7d)" suffix that notifications use but the popover doesn't need.
    private static func shortTitle(_ label: String) -> String {
        label
            .replacingOccurrences(of: " (7d)", with: "")
            .replacingOccurrences(of: " (5h)", with: "")
    }
}
