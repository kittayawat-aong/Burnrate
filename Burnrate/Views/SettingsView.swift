import SwiftUI

/// Preferences window content: a sidebar with one pane per topic.
struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var viewModel: UsageViewModel
    @State private var pane: Pane = .ai

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Theme.line.frame(width: 1)
            VStack(alignment: .leading, spacing: 0) {
                Text(pane.title)
                    .font(.system(size: 20, weight: .bold))
                    .padding(.horizontal, 24)
                    .padding(.top, 18)
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .frame(minWidth: 720, idealWidth: 760, minHeight: 520, idealHeight: 610)
        .foregroundStyle(Theme.text)
        .background(Theme.surface)
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(spacing: 3) {
            ForEach(Pane.allCases) { item in
                sidebarButton(item)
            }
            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.top, 14)
        .frame(width: 184)
        .background(Theme.text.opacity(0.04))
    }

    private func sidebarButton(_ item: Pane) -> some View {
        let isSelected = pane == item
        return Button {
            pane = item
        } label: {
            HStack(spacing: 9) {
                item.icon.view(size: 17)
                    .foregroundStyle(Theme.secondaryText)
                Text(item.title)
                    .font(.system(size: 13, weight: .medium))
                Spacer()
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(isSelected ? Theme.track : .clear, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        switch pane {
        case .ai: AIPane(settings: settings, viewModel: viewModel)
        case .display: DisplayPane(settings: settings, viewModel: viewModel)
        case .alerts: AlertsPane(settings: settings)
        case .general: GeneralPane(settings: settings)
        case .claudeCode: ClaudeCodePane(settings: settings)
        case .diagnostics: DiagnosticsPane(settings: settings)
        case .about: AboutPane(settings: settings)
        }
    }

    enum Pane: String, CaseIterable, Identifiable {
        case ai, display, alerts, general, claudeCode, diagnostics, about
        var id: String { rawValue }

        var title: String {
            switch self {
            case .ai: return "AI"
            case .display: return "Display"
            case .alerts: return "Alerts"
            case .general: return "General"
            case .claudeCode: return "Claude Code"
            case .diagnostics: return "Diagnostics"
            case .about: return "About"
            }
        }

        var icon: ThemeIcon {
            switch self {
            case .ai: return .focus
            case .display: return .screen
            case .alerts: return .bell
            case .general: return .general
            case .claudeCode: return .claude
            case .diagnostics: return .log
            case .about: return .info
            }
        }
    }
}
