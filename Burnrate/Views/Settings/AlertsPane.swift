import SwiftUI

struct AlertsPane: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        Form {
            Section {
                LabeledContent {
                    PercentSlider(title: "Warn from", value: $settings.notifyThreshold, range: 50...95, step: 5)
                        .frame(width: 230)
                } label: {
                    SettingLabel(title: "Warn from", detail: "Below this, nothing turns red and no warning is sent")
                }
            }

            Section("Send a notification when") {
                Toggle(isOn: $settings.notifyRunOutEarly) {
                    SettingLabel(
                        title: "Usage will run out before the reset",
                        detail: "Only from \(Int(settings.notifyThreshold))% used"
                    )
                }
                Toggle("Usage reaches \(Int(settings.notifyThreshold))%", isOn: $settings.notifyEnabled)
                Toggle("A limit resets", isOn: $settings.notifyOnReset)
            }

            Section {
                LabeledContent {
                    Button("Send test", action: sendTest)
                } label: {
                    SettingLabel(
                        title: "Check that notifications work",
                        detail: "Nothing appears? Allow Burnrate in System Settings, Notifications."
                    )
                }
            }
        }
        .settingsForm()
    }

    private func sendTest() {
        NotificationService.send(title: "Burnrate", body: "Notifications are working.")
    }
}
