import SwiftUI

struct GeneralPane: View {
    @ObservedObject var settings: AppSettings
    @State private var launchAtLogin = LaunchAtLogin.isEnabled

    private static let pollIntervals = [1, 2, 5, 10, 15, 30]

    var body: some View {
        Form {
            Section {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newValue in
                        if !LaunchAtLogin.set(newValue) {
                            launchAtLogin = LaunchAtLogin.isEnabled
                        }
                    }
                Toggle("24-hour clock", isOn: $settings.use24HourClock)
                Picker(selection: $settings.pollIntervalMinutes) {
                    ForEach(Self.pollIntervals, id: \.self) { minutes in
                        Text(minutes == 1 ? "1 minute" : "\(minutes) minutes").tag(minutes)
                    }
                } label: {
                    SettingLabel(
                        title: "Check usage every",
                        detail: "Waits longer by itself when a service limits requests"
                    )
                }
            }

            Section {
                Picker(selection: $settings.caffeinateMode) {
                    ForEach(CaffeinateMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                } label: {
                    SettingLabel(
                        title: "Keep awake",
                        detail: "Start it from the cup button in the popover. Closing the lid still sleeps the Mac unless an external display and power are connected."
                    )
                }
            }
        }
        .settingsForm()
    }
}
