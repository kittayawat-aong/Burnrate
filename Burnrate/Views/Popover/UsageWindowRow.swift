import SwiftUI

/// A longer window (weekly, monthly, per model) as a bar with its projection.
struct UsageWindowRow: View {
    let window: UsageWindow
    let provider: MenuBarProvider
    let use24Hour: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(window.title)
                    .font(.system(size: 13, weight: .medium))
                Spacer()
                Text("\(Int(window.period.utilization))%")
                    .font(.system(size: 15, weight: .semibold))
                    .monospacedDigit()
            }
            UsageBar(
                usedFraction: window.period.utilization / 100,
                elapsedFraction: window.pace?.elapsedFraction,
                color: window.isAlarming ? Theme.alarm : Theme.color(for: provider)
            )
            detail
        }
        .accessibilityElement(children: .combine)
    }

    private var detail: some View {
        HStack(spacing: 5) {
            if window.isRunOutWarning { ThemeIcon.warning.view(size: 13) }
            Text(PaceText(window: window, use24Hour: use24Hour).rowDetail)
                .monospacedDigit()
        }
        .font(.system(size: 12, weight: window.isRunOutWarning ? .semibold : .regular))
        .foregroundStyle(window.isRunOutWarning ? Theme.alarmText : Theme.secondaryText)
    }
}

private struct UsageBar: View {
    let usedFraction: Double
    let elapsedFraction: Double?
    let color: Color

    private static let height: CGFloat = 6

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.track)
                    .frame(height: Self.height)
                Capsule().fill(color)
                    .frame(width: geometry.size.width * min(max(usedFraction, 0), 1), height: Self.height)
                if let elapsedFraction {
                    tick.offset(x: geometry.size.width * elapsedFraction - 3)
                }
            }
            // The tick is taller than the bar, so center both on the row.
            .frame(height: geometry.size.height)
        }
        .frame(height: Self.height)
    }

    private var tick: some View {
        Capsule()
            .fill(Theme.text)
            .frame(width: 2, height: Self.height + 8)
            .padding(2)
            .background(Theme.surface, in: Capsule())
    }
}
