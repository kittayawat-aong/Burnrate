import AppKit
import SwiftUI

struct ClaudeCodePane: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var claudeSettings = ClaudeSettingsService.shared

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $settings.claudeLiveUsage) {
                    SettingLabel(
                        title: "Follow Claude Code as it works",
                        detail: "Updates usage about once a minute while Claude Code is replying"
                    )
                }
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

            Section {
                LabeledContent {
                    Button("Open Claude") { NSWorkspace.shared.open(ClaudeLinks.usage) }
                } label: {
                    SettingLabel(
                        title: "Limit resets",
                        detail: "See whether you have one and use it on Claude's Usage page. Using a reset can't be undone."
                    )
                }
            }
        }
        .settingsForm()
    }
}
