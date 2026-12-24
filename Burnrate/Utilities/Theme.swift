import AppKit
import SwiftUI

/// Burnrate's colors, defined once in Assets.xcassets/Theme with a light and a
/// dark value each. Views use these instead of picking their own colors.
enum Theme {
    static let surface = Color("ThemeSurface")
    static let line = Color("ThemeLine")
    static let track = Color("ThemeTrack")
    static let text = Color("ThemeText")
    static let secondaryText = Color("ThemeSecondaryText")
    static let control = Color("ThemeControl")
    static let alarm = Color("ThemeAlarm")
    static let alarmText = Color("ThemeAlarmText")
    static let muted = Color("ThemeMuted")
    static let live = Color("ThemeLive")

    static func color(for provider: MenuBarProvider) -> Color {
        Color(colorName(for: provider))
    }

    static func nsColor(for provider: MenuBarProvider) -> NSColor {
        nsColor(named: colorName(for: provider))
    }

    static var nsSurface: NSColor { nsColor(named: "ThemeSurface") }
    static var nsAlarm: NSColor { nsColor(named: "ThemeAlarm") }
    static var nsAlarmText: NSColor { nsColor(named: "ThemeAlarmText") }
    static var nsMuted: NSColor { nsColor(named: "ThemeMuted") }

    private static func colorName(for provider: MenuBarProvider) -> String {
        switch provider {
        case .claude: return "ThemeClaude"
        case .codex: return "ThemeCodex"
        case .glm: return "ThemeGLM"
        }
    }

    private static func nsColor(named name: String) -> NSColor {
        guard let color = NSColor(named: name) else {
            assertionFailure("Missing color asset \(name)")
            return .labelColor
        }
        return color
    }
}

/// The line icons in Assets.xcassets/Icons. Raw values are asset names.
enum ThemeIcon: String {
    case claude = "IconClaude"
    case codex = "IconCodex"
    case glm = "IconGLM"
    case refresh = "IconRefresh"
    case settings = "IconSettings"
    case keepAwake = "IconKeepAwake"
    case power = "IconPower"
    case warning = "IconWarning"
    case chevronDown = "IconChevronDown"
    case focus = "IconFocus"
    case screen = "IconScreen"
    case bell = "IconBell"
    case general = "IconGeneral"
    case log = "IconLog"
    case info = "IconInfo"
    case copy = "IconCopy"
    case check = "IconCheck"
    case download = "IconDownload"
    case upload = "IconUpload"

    static func provider(_ provider: MenuBarProvider) -> ThemeIcon {
        switch provider {
        case .claude: return .claude
        case .codex: return .codex
        case .glm: return .glm
        }
    }

    func view(size: CGFloat) -> some View {
        Image(rawValue)
            .resizable()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Borderless icon button used in the popover and network card.
struct IconButton: View {
    let icon: ThemeIcon
    let label: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            icon.view(size: 16)
                .foregroundStyle(Theme.secondaryText)
                .frame(width: 28, height: 28)
                .background(isHovered ? Theme.control : .clear, in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(label)
        .accessibilityLabel(label)
    }
}
