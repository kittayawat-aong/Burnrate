import SwiftUI

struct ClaudeCodePane: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var claudeSettings = ClaudeSettingsService.shared

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $settings.claudeAutoRenewToken) {
                    SettingLabel(
                        title: "Renew sign-in automatically",
                        detail: "Runs Claude Code once when the token expires. Uses a little quota and may start a new 5-hour session."
                    )
                }
                Toggle(isOn: $claudeSettings.includeCoAuthoredBy) {
                    SettingLabel(
                        title: "Add Co-Authored-By to commits",
                        detail: "Marks commits made by Claude Code. Saved in ~/.claude/settings.json."
                    )
                }
            }
        }
        .settingsForm()
    }
}
