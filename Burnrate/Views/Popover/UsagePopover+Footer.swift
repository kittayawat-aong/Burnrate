import SwiftUI

/// Bottom row: which AI is in focus, keep-awake, and quit.
extension UsagePopover {
    var footer: some View {
        VStack(spacing: 10) {
            Theme.line.frame(height: 1)
            HStack(spacing: 4) {
                focusMenu
                Spacer(minLength: 0)
                keepAwakeMenu
                IconButton(icon: .power, label: "Quit Burnrate", action: onQuit)
            }
        }
    }

    // MARK: - AI in focus

    private var focusMenu: some View {
        Menu {
            ForEach(MenuBarProvider.allCases.filter(settings.isTracking)) { provider in
                Toggle(isOn: focusBinding(for: provider)) {
                    Text(focusTitle(for: provider))
                }
            }
            Divider()
            Button("Choose AIs in Settings", action: onOpenSettings)
        } label: {
            HStack(spacing: 6) {
                ThemeIcon.provider(settings.menuBarProvider).view(size: 15)
                    .foregroundStyle(Theme.color(for: settings.menuBarProvider))
                Text(settings.menuBarProvider.title)
                    .font(.system(size: 13, weight: .semibold))
                ThemeIcon.chevronDown.view(size: 14)
                    .foregroundStyle(Theme.secondaryText)
            }
            .padding(.leading, 9)
            .padding(.trailing, 7)
            .frame(height: 28)
            .background(Theme.control, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Choose which AI to show")
        .accessibilityLabel("Showing \(settings.menuBarProvider.title)")
    }

    private func focusBinding(for provider: MenuBarProvider) -> Binding<Bool> {
        Binding(
            get: { settings.menuBarProvider == provider },
            set: { _ in settings.focus(on: provider) }
        )
    }

    private func focusTitle(for provider: MenuBarProvider) -> String {
        guard let headline = viewModel.usage(for: provider).headline else { return provider.title }
        return "\(provider.title)  \(Int(headline.period.utilization))%"
    }

    // MARK: - Keep awake

    private var keepAwakeMenu: some View {
        Menu {
            if caffeinate.isActive {
                Button("Turn Off") { caffeinate.stop() }
                Divider()
            }
            ForEach(CaffeinateService.durations, id: \.self) { duration in
                Button(CaffeinateService.label(for: duration)) {
                    caffeinate.start(duration: duration, mode: settings.caffeinateMode)
                }
            }
        } label: {
            HStack(spacing: 6) {
                ThemeIcon.keepAwake.view(size: 16)
                if caffeinate.isActive {
                    Text(keepAwakeText)
                        .font(.system(size: 12))
                        .monospacedDigit()
                }
            }
            .foregroundStyle(Theme.secondaryText)
            .padding(.horizontal, 6)
            .frame(height: 28)
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(caffeinate.isActive ? "Keep awake is on" : "Keep Mac awake")
        .accessibilityLabel(caffeinate.isActive ? keepAwakeText : "Keep Mac awake")
    }

    private var keepAwakeText: String {
        guard let end = caffeinate.endsAt else { return "Awake" }
        return "Awake until \(clock(end))"
    }
}
