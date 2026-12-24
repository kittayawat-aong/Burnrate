import SwiftUI

/// Download (filled) and upload lines for the last minute. New samples enter
/// at the right, so the graph fills in from there after the card opens.
struct SpeedGraph: View {
    let samples: [NetworkSpeedMonitor.Sample]

    /// Keeps idle background traffic from filling the whole graph.
    private static let minimumScale = 100.0 * 1024
    private static let dotRadius: CGFloat = 4.5

    private var scale: Double {
        let highest = samples.map { max($0.downloadRate, $0.uploadRate) }.max() ?? 0
        return max(highest, Self.minimumScale)
    }

    var body: some View {
        Canvas { context, size in
            var baseline = Path()
            baseline.move(to: CGPoint(x: 0, y: size.height - 0.5))
            baseline.addLine(to: CGPoint(x: size.width, y: size.height - 0.5))
            context.stroke(baseline, with: .color(Theme.line))

            let downloads = points(samples.map(\.downloadRate), in: size)
            let uploads = points(samples.map(\.uploadRate), in: size)
            guard let first = downloads.first, let last = downloads.last else { return }

            let downloadLine = curve(through: downloads)
            var area = downloadLine
            area.addLine(to: CGPoint(x: last.x, y: size.height - 1))
            area.addLine(to: CGPoint(x: first.x, y: size.height - 1))
            area.closeSubpath()

            let lineStyle = StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
            context.fill(area, with: .color(Theme.live.opacity(0.16)))
            context.stroke(curve(through: uploads), with: .color(Theme.muted), style: lineStyle)
            context.stroke(downloadLine, with: .color(Theme.live), style: lineStyle)

            let dot = CGRect(
                x: last.x - Self.dotRadius,
                y: last.y - Self.dotRadius,
                width: Self.dotRadius * 2,
                height: Self.dotRadius * 2
            )
            context.fill(Path(ellipseIn: dot), with: .color(Theme.live))
            context.stroke(Path(ellipseIn: dot), with: .color(Theme.surface), lineWidth: 2)
        }
        .accessibilityLabel("Speed over the last 60 seconds")
    }

    private func points(_ rates: [Double], in size: CGSize) -> [CGPoint] {
        let rightEdge = size.width - Self.dotRadius - 1
        let step = rightEdge / CGFloat(NetworkSpeedMonitor.historyLength - 1)
        let usableHeight = size.height - 9
        return rates.enumerated().map { index, rate in
            let stepsFromNewest = CGFloat(rates.count - 1 - index)
            return CGPoint(
                x: rightEdge - stepsFromNewest * step,
                y: size.height - 3 - usableHeight * rate / scale
            )
        }
    }

    /// Smooth line through every point. Control points share the endpoints'
    /// heights, so the curve never dips below zero between samples.
    private func curve(through points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)

        var previous = first
        for point in points.dropFirst() {
            let middle = (previous.x + point.x) / 2
            path.addCurve(
                to: point,
                control1: CGPoint(x: middle, y: previous.y),
                control2: CGPoint(x: middle, y: point.y)
            )
            previous = point
        }
        return path
    }
}
