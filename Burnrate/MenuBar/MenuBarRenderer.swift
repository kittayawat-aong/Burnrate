import AppKit
import SwiftUI

/// Draws a `MenuBarStatus` as the image and title of an NSStatusItem button.
enum MenuBarRenderer {
    private static let gaugeSize: CGFloat = 18
    private static let gaugeLineWidth: CGFloat = 3
    private static let iconSize: CGFloat = 16

    // MARK: - Gauge

    static func gaugeImage(for status: MenuBarStatus) -> NSImage {
        let usedColor = gaugeColor(for: status)
        let fraction = status.gaugeFraction ?? 0
        let size = NSSize(width: gaugeSize, height: gaugeSize)

        let image = NSImage(size: size, flipped: true) { rect in
            stroke(fraction: 1, in: rect, color: .labelColor.withAlphaComponent(0.22))
            if fraction > 0 {
                stroke(fraction: fraction, in: rect, color: usedColor)
            }
            return true
        }
        // Redraw each time so the colors follow the menu bar's appearance.
        image.cacheMode = .never
        image.isTemplate = false
        image.accessibilityDescription = "\(status.provider.title) usage"
        return image
    }

    private static func gaugeColor(for status: MenuBarStatus) -> NSColor {
        switch status.tint {
        case .provider: return Theme.nsColor(for: status.provider)
        case .alarm: return Theme.nsAlarm
        case .muted: return Theme.nsMuted
        }
    }

    private static func stroke(fraction: Double, in rect: NSRect, color: NSColor) {
        let path = NSBezierPath()
        path.appendArc(
            withCenter: NSPoint(x: rect.midX, y: rect.midY),
            radius: (rect.width - gaugeLineWidth) / 2,
            startAngle: GaugeGeometry.startAngle,
            endAngle: GaugeGeometry.angle(at: fraction)
        )
        path.lineWidth = gaugeLineWidth
        path.lineCapStyle = .round
        color.setStroke()
        path.stroke()
    }

    // MARK: - Title

    static func title(for status: MenuBarStatus) -> NSAttributedString {
        let title = NSMutableAttributedString()
        for item in status.items {
            title.append(NSAttributedString(string: " ", attributes: [.font: font(for: .primary)]))
            title.append(attributedItem(item))
        }
        return title
    }

    private static func attributedItem(_ item: MenuBarStatus.Item) -> NSAttributedString {
        switch item {
        case .text(let string, let tone):
            return NSAttributedString(string: string, attributes: [
                .foregroundColor: color(for: tone),
                .font: font(for: tone)
            ])
        case .icon(let icon, let tone):
            return attachment(imageNamed: icon.rawValue, color: color(for: tone))
        case .network(let connection):
            let tone: MenuBarStatus.Tone = connection == .offline ? .secondary : .primary
            return attachment(imageNamed: connection.assetName, color: color(for: tone))
        }
    }

    private static func font(for tone: MenuBarStatus.Tone) -> NSFont {
        let size = NSFont.menuBarFont(ofSize: 0).pointSize
        return .monospacedDigitSystemFont(ofSize: size, weight: tone == .primary ? .medium : .regular)
    }

    private static func color(for tone: MenuBarStatus.Tone) -> NSColor {
        switch tone {
        case .primary: return .labelColor
        case .secondary: return .secondaryLabelColor
        case .alarm: return Theme.nsAlarmText
        }
    }

    /// Icon drawn inline with the text, centered on its capital letters.
    private static func attachment(imageNamed name: String, color: NSColor) -> NSAttributedString {
        guard let icon = NSImage(named: name) else {
            assertionFailure("Missing image asset \(name)")
            return NSAttributedString()
        }
        let size = NSSize(width: iconSize, height: iconSize)
        let tinted = NSImage(size: size, flipped: false) { rect in
            icon.draw(in: rect)
            // Replaces the icon's own color completely, so see-through
            // colors don't mix with the black it is drawn in.
            color.setFill()
            rect.fill(using: .sourceIn)
            return true
        }
        tinted.cacheMode = .never

        let attachment = NSTextAttachment()
        attachment.image = tinted
        let capHeight = font(for: .primary).capHeight
        attachment.bounds = NSRect(x: 0, y: (capHeight - iconSize) / 2, width: iconSize, height: iconSize)
        return NSAttributedString(attachment: attachment)
    }
}

/// The same content in SwiftUI, for the live preview in Settings.
struct MenuBarPreview: View {
    let status: MenuBarStatus

    var body: some View {
        HStack(spacing: 5) {
            Image(nsImage: MenuBarRenderer.gaugeImage(for: status))
            ForEach(Array(status.items.enumerated()), id: \.offset) { _, item in
                itemView(item)
            }
        }
        .font(.system(size: 14))
        .monospacedDigit()
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func itemView(_ item: MenuBarStatus.Item) -> some View {
        switch item {
        case .text(let string, let tone):
            Text(string)
                .fontWeight(tone == .primary ? .medium : .regular)
                .foregroundStyle(color(for: tone))
        case .icon(let icon, let tone):
            icon.view(size: 16)
                .foregroundStyle(color(for: tone))
        case .network(let connection):
            Image(connection.assetName)
                .resizable()
                .frame(width: 16, height: 16)
                .foregroundStyle(connection == .offline ? Theme.secondaryText : Theme.text)
        }
    }

    private func color(for tone: MenuBarStatus.Tone) -> Color {
        switch tone {
        case .primary: return Theme.text
        case .secondary: return Theme.secondaryText
        case .alarm: return Theme.alarmText
        }
    }
}
