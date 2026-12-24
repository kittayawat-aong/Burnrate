import SwiftUI

/// Which AI is shown, and which others are tracked in the background.
struct AIPane: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var viewModel: UsageViewModel

    var body: some View {
        Form {
            Section {
                ForEach(MenuBarProvider.allCases) { provider in
                    row(for: provider)
                }
            } header: {
                Text("Show in the menu bar and popover")
            } footer: {
                captionFooter("Burnrate shows one AI at a time. Others you track keep updating in the background, can still send alerts, and are one click away at the bottom of the popover.")
            }
        }
        .settingsForm()
    }

    private func row(for provider: MenuBarProvider) -> some View {
        let isShown = settings.menuBarProvider == provider
        return HStack(spacing: 12) {
            Button {
                settings.focus(on: provider)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: isShown ? "largecircle.fill.circle" : "circle")
                        .font(.system(size: 18))
                        .foregroundStyle(isShown ? Color.accentColor : Theme.muted)
                    ThemeIcon.provider(provider).view(size: 20)
                        .foregroundStyle(Theme.color(for: provider))
                    SettingLabel(title: name(of: provider), detail: detail(for: provider))
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Show \(name(of: provider))")
            .accessibilityAddTraits(isShown ? .isSelected : [])

            Text("Track")
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondaryText)
            Toggle("Track \(name(of: provider))", isOn: trackingBinding(for: provider))
                .labelsHidden()
                .toggleStyle(.switch)
                .disabled(isShown)
                .help(isShown ? "The AI you are showing is always tracked" : "Keep updating in the background")
        }
    }

    private func trackingBinding(for provider: MenuBarProvider) -> Binding<Bool> {
        Binding(
            get: { settings.isTracking(provider) },
            set: { settings.setTracking($0, for: provider) }
        )
    }

    private func name(of provider: MenuBarProvider) -> String {
        provider == .glm ? "GLM (z.ai)" : provider.title
    }

    private func detail(for provider: MenuBarProvider) -> String {
        let source: String
        switch provider {
        case .claude: source = "Uses your Claude Code sign-in"
        case .codex: source = "Uses your ChatGPT sign-in from Codex"
        case .glm: source = "Uses the key saved by opencode"
        }
        let accountRows = viewModel.usage(for: provider).accountRows
        guard let plan = accountRows.first(where: { $0.label == "Plan" })?.value else { return source }
        return "\(source), \(plan) plan"
    }
}
