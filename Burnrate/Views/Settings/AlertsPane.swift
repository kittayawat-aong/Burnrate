import SwiftUI

struct AlertsPane: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        Form {
            Section("Send a notification when") {
                Toggle(isOn: $settings.notifyRunOutEarly) {
                    SettingLabel(
                        title: "Usage will run out before the reset",
                        detail: "Based on how fast you have used it so far"
                    )
                }
                Toggle("Usage is high", isOn: $settings.notifyEnabled)
                LabeledContent("High means") {
                    PercentSlider(title: "Threshold", value: $settings.notifyThreshold, range: 50...95, step: 5)
                        .frame(width: 230)
                }
                .disabled(!settings.notifyEnabled)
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
