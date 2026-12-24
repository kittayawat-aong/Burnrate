import SwiftUI

/// What the menu bar and popover include, with a live preview.
struct DisplayPane: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var viewModel: UsageViewModel
    @ObservedObject private var caffeinate = CaffeinateService.shared
    @ObservedObject private var network = NetworkMonitorService.shared

    var body: some View {
        Form {
            Section {
                MenuBarPreview(status: previewStatus)
                    .frame(maxWidth: .infinity, minHeight: 34)
            }

            Section("Menu bar") {
                Toggle("Usage percentage", isOn: $settings.menuBarShowSession)
                Toggle("Time to reset", isOn: $settings.menuBarShowCountdown)
                Toggle(isOn: $settings.menuBarShowWeekly) {
                    SettingLabel(title: "Longer window", detail: "Weekly for Claude and Codex, monthly for GLM")
                }
                Toggle("Only the percentage on small screens", isOn: $settings.menuBarAutoCompact)
                Picker(selection: $settings.networkIconStyle) {
                    ForEach(NetworkIconStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                } label: {
                    SettingLabel(
                        title: "Wi-Fi / LAN icon",
                        detail: "Next to usage adds speed and IP address to the main popover"
                    )
                }
            }

            Section("Popover") {
                Toggle("Weekly usage", isOn: $settings.popoverShowWeekly)
                Toggle("Tokens today", isOn: $settings.popoverShowTokens)
                Toggle("Account details", isOn: $settings.popoverShowAccount)
            }
        }
        .settingsForm()
    }

    /// Always the full-width version, so every toggle has a visible effect.
    private var previewStatus: MenuBarStatus {
        MenuBarStatus(
            usage: viewModel.usage(for: settings.menuBarProvider),
            settings: settings,
            isCompact: false,
            isLoading: viewModel.isAnyLoading,
            isKeepAwakeOn: caffeinate.isActive,
            connection: network.connection
        )
    }
}
