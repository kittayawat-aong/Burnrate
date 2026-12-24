import SwiftUI

/// Geometry of the 270° gauge, shared by the popover and the menu bar icon.
enum GaugeGeometry {
    static let sweep = 270.0
    static let startAngle = 135.0

    /// Angle in degrees for a 0–1 fraction, clockwise from the right.
    static func angle(at fraction: Double) -> Double {
        startAngle + sweep * min(max(fraction, 0), 1)
    }
}

struct GaugeArc: Shape {
    let fraction: Double
    let lineWidth: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addArc(
            center: CGPoint(x: rect.midX, y: rect.midY),
            radius: min(rect.width, rect.height) / 2 - lineWidth / 2,
            startAngle: .degrees(GaugeGeometry.startAngle),
            endAngle: .degrees(GaugeGeometry.angle(at: fraction)),
            clockwise: false
        )
        return path
    }
}

/// Short line across the gauge at the point in the window we are at now.
private struct GaugeTick: Shape {
    let fraction: Double
    let lineWidth: CGFloat
    let overhang: CGFloat

    func path(in rect: CGRect) -> Path {
        let radians = CGFloat(GaugeGeometry.angle(at: fraction) * .pi / 180)
        let outer = min(rect.width, rect.height) / 2
        let center = CGPoint(x: rect.midX, y: rect.midY)
        func point(_ radius: CGFloat) -> CGPoint {
            CGPoint(x: center.x + radius * cos(radians), y: center.y + radius * sin(radians))
        }

        var path = Path()
        path.move(to: point(outer - lineWidth - overhang))
        path.addLine(to: point(outer + overhang))
        return path
    }
}

/// The big gauge: how much is used, and how much of the time has passed.
struct UsageGauge: View {
    let window: UsageWindow
    let color: Color

    private static let diameter: CGFloat = 169
    private static let lineWidth: CGFloat = 17

    private var usedFraction: Double { window.period.utilization / 100 }

    var body: some View {
        ZStack {
            arc(fraction: 1, color: Theme.track)
            if usedFraction > 0 {
                arc(fraction: usedFraction, color: color)
            }
            if let elapsed = window.pace?.elapsedFraction {
                tick(at: elapsed)
            }
            VStack(spacing: 0) {
                Text("\(Int(window.period.utilization))%")
                    .font(.system(size: 46, weight: .semibold))
                    .tracking(-1.5)
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: 104)
                Text(window.spanText)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .frame(width: Self.diameter, height: Self.diameter)
        .padding(.top, 8)
        // The gauge is open at the bottom, so the text below can move up.
        .padding(.bottom, -14)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Int(window.period.utilization))% \(window.spanText) used")
    }

    private func arc(fraction: Double, color: Color) -> some View {
        GaugeArc(fraction: fraction, lineWidth: Self.lineWidth)
            .stroke(color, style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round))
    }

    private func tick(at fraction: Double) -> some View {
        let shape = GaugeTick(fraction: fraction, lineWidth: Self.lineWidth, overhang: 4)
        return ZStack {
            shape.stroke(Theme.surface, style: StrokeStyle(lineWidth: 7, lineCap: .round))
            shape.stroke(Theme.text, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        }
    }
}

/// The gauge with its verdict and projection.
struct UsageHero: View {
    let window: UsageWindow
    let provider: MenuBarProvider
    let use24Hour: Bool

    var body: some View {
        let text = PaceText(window: window, use24Hour: use24Hour)
        VStack(spacing: 2) {
            UsageGauge(window: window, color: window.isAlarming ? Theme.alarm : Theme.color(for: provider))
            if let verdict = text.verdict {
                HStack(spacing: 5) {
                    if window.isRunOutWarning { ThemeIcon.warning.view(size: 14) }
                    Text(verdict)
                }
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(window.isRunOutWarning ? Theme.alarmText : Theme.text)
            }
            Text(text.headlineDetail)
                .monospacedDigit()
            if let elapsed = window.pace?.elapsedFraction {
                HStack(spacing: 7) {
                    Capsule().fill(Theme.text).frame(width: 2, height: 11)
                    Text("\(Int((elapsed * 100).rounded()))% of the time has passed")
                }
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(Theme.secondaryText)
        .frame(maxWidth: .infinity)
    }
}
