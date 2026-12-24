import AppKit
import SwiftUI

struct AboutPane: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var updates = UpdateController.shared

    private let githubURL = URL(string: "https://github.com/kittayawat-aong/Burnrate")!
    private let contactEmail = "kittayawat.aong@gmail.com"

    var body: some View {
        VStack(spacing: 6) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 112, height: 112)
                .accessibilityHidden(true)
            Text("Burnrate")
                .font(.system(size: 20, weight: .bold))
            Text("Claude Code and Codex usage in your menu bar")
            Text("Version \(AppInfo.version)")
                .monospacedDigit()
                .foregroundStyle(Theme.secondaryText)

            updateControls
                .padding(.top, 14)

            VStack(spacing: 6) {
                Text("Made by Nonthawat K. MIT License")
                    .foregroundStyle(Theme.secondaryText)
                Link("github.com/kittayawat-aong/Burnrate", destination: githubURL)
                    .foregroundStyle(.link)
                Link(contactEmail, destination: URL(string: "mailto:\(contactEmail)")!)
                    .foregroundStyle(.link)
            }
            .padding(.top, 18)
        }
        .font(.system(size: 13))
        .frame(maxWidth: .infinity)
        .padding(.top, 40)
    }

    // MARK: - Updates

    private var updateControls: some View {
        VStack(spacing: 10) {
            UpdateNotice(updates: updates)
                .frame(width: 340)
            if let statusText {
                Text(statusText)
                    .foregroundStyle(Theme.secondaryText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
            }
            Button("Check for updates") {
                Task { await updates.check() }
            }
            .disabled(isBusy)
            Toggle("Check automatically once a day", isOn: $settings.updateCheckAutomatically)
        }
    }

    private var isBusy: Bool {
        switch updates.state {
        case .checking, .installing: return true
        case .idle, .upToDate, .available, .installFailed, .updated: return false
        }
    }

    private var statusText: String? {
        if let error = updates.checkError { return error }
        switch updates.state {
        case .checking: return "Checking for updates"
        case .upToDate: return "You have the latest version"
        case .idle, .available, .installing, .installFailed, .updated: return nil
        }
    }
}
