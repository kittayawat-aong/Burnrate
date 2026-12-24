import AppKit
import SwiftUI

struct AboutPane: View {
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
}
