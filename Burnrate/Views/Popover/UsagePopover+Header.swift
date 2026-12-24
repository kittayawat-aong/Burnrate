import SwiftUI

/// Title, when the values were last updated, and the refresh/settings buttons.
extension UsagePopover {
    var header: some View {
        HStack(spacing: 8) {
            logo
            Text("Burnrate")
                .font(.system(size: 15, weight: .semibold))
            Spacer(minLength: 0)
            Text(updatedText)
                .font(.system(size: 12))
                .monospacedDigit()
                .foregroundStyle(Theme.secondaryText)
                .help(nextUpdateText)
            HStack(spacing: 2) {
                refreshButton
                IconButton(icon: .settings, label: "Settings", action: onOpenSettings)
            }
        }
    }

    private var logo: some View {
        ZStack {
            GaugeArc(fraction: 1, lineWidth: 4)
                .stroke(Theme.track, style: StrokeStyle(lineWidth: 4, lineCap: .round))
            GaugeArc(fraction: 0.62, lineWidth: 4)
                .stroke(Theme.color(for: .claude), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        }
        .frame(width: 22, height: 22)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var refreshButton: some View {
        if viewModel.isAnyLoading {
            ProgressView()
                .controlSize(.small)
                .frame(width: 28, height: 28)
        } else {
            IconButton(icon: .refresh, label: "Refresh now", action: onRefresh)
        }
    }

    private var updatedText: String {
        guard let updated = usage.lastUpdated else { return "Not updated" }
        return "Updated \(clock(updated))"
    }

    private var nextUpdateText: String {
        guard let next = viewModel.nextUpdate else { return "No update scheduled" }
        return "Next update at \(clock(next)), in \(TimeFormatter.countdownWithSeconds(to: next))"
    }
}
