import Foundation

/// What the menu bar item shows, described without any drawing. The real
/// status item and the preview in Settings both render from this.
struct MenuBarStatus {
    enum Tint {
        case provider
        case alarm
        /// Values are old, or there is nothing to show yet.
        case muted
    }

    enum Item {
        case text(String, Tone)
        case icon(ThemeIcon, Tone)
        case network(NetworkConnection)
    }

    enum Tone {
        case primary
        case secondary
        case alarm
    }

    let provider: MenuBarProvider
    /// 0–1 share used, or nil for an empty gauge.
    let gaugeFraction: Double?
    let tint: Tint
    let items: [Item]

    /// - Parameter isCompact: true on small screens, where only the percentage fits.
    init(
        usage: ProviderUsage,
        settings: AppSettings,
        isCompact: Bool,
        isLoading: Bool,
        isKeepAwakeOn: Bool,
        connection: NetworkConnection
    ) {
        provider = usage.provider

        var items = Self.usageItems(usage: usage, settings: settings, isCompact: isCompact, isLoading: isLoading)
        if isKeepAwakeOn {
            items.append(.icon(.keepAwake, .primary))
        }
        if settings.networkIconStyle == .inline {
            items.append(.network(connection))
        }
        self.items = items

        guard let headline = usage.headline, !usage.needsSignIn else {
            gaugeFraction = nil
            tint = .muted
            return
        }
        gaugeFraction = headline.period.utilization / 100
        if usage.isStale {
            tint = .muted
        } else {
            tint = headline.isAlarming ? .alarm : .provider
        }
    }

    private static func usageItems(
        usage: ProviderUsage,
        settings: AppSettings,
        isCompact: Bool,
        isLoading: Bool
    ) -> [Item] {
        if usage.needsSignIn { return [.text("Sign in", .primary)] }

        guard let headline = usage.headline else {
            let hasFailed = usage.errorMessage != nil && !isLoading
            return hasFailed ? [.icon(.warning, .secondary)] : [.text("…", .secondary)]
        }

        var items: [Item] = []
        if settings.menuBarShowSession {
            let tone: Tone = usage.isStale ? .secondary : .primary
            items.append(.text(percentText(headline), tone))
        }
        if usage.isStale {
            items.append(.icon(.warning, .secondary))
            return items
        }
        if settings.menuBarShowCountdown, !isCompact, let time = timeItem(headline, use24Hour: settings.use24HourClock) {
            items.append(time)
        }
        if settings.menuBarShowWeekly, !isCompact, let longer = usage.longerWindows.first {
            let span = longer.shortSpan.map { "\($0) " } ?? ""
            items.append(.text(span + percentText(longer), longer.isAlarming ? .alarm : .secondary))
        }
        return items
    }

    private static func percentText(_ window: UsageWindow) -> String {
        "\(Int(window.period.utilization))%"
    }

    /// When the limit runs out, once that is worth a warning, else time to reset.
    private static func timeItem(_ window: UsageWindow, use24Hour: Bool) -> Item? {
        if window.isRunOutWarning, let runsOutAt = window.pace?.runsOutAt, runsOutAt > Date() {
            return .text("out \(TimeFormatter.moment(runsOutAt, use24Hour: use24Hour))", .alarm)
        }
        guard let resetsAt = window.period.resetsAt else { return nil }
        return .text(TimeFormatter.compactCountdown(to: resetsAt), .secondary)
    }
}
