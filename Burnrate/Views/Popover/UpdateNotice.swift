import AppKit
import SwiftUI

/// Card for a new version. Empty while there is nothing to tell.
struct UpdateNotice: View {
    @ObservedObject var updates: UpdateController

    var body: some View {
        switch updates.state {
        case .available(let release):
            available(release)
        case .installing(let release):
            NoticeCard {
                ProgressView().controlSize(.small)
            } content: {
                NoticeText(title: "Updating to \(release.version)", detail: "Burnrate will close and open again.")
            }
        case .installFailed(let release, let message):
            NoticeCard {
                ThemeIcon.warning.view(size: 18).foregroundStyle(Theme.alarm)
            } content: {
                NoticeText(title: "Could not update to \(release.version)", detail: message)
                HStack(spacing: 6) {
                    NoticeButton("Try again") { updates.install(release) }
                    NoticeButton("Download") { NSWorkspace.shared.open(release.page) }
                }
            }
        case .updated(let version):
            NoticeCard {
                ThemeIcon.check.view(size: 18).foregroundStyle(Theme.live)
            } content: {
                NoticeText(title: "Updated to \(version)", detail: nil)
            }
        case .idle, .checking, .upToDate:
            EmptyView()
        }
    }

    private func available(_ release: AppRelease) -> some View {
        NoticeCard {
            ThemeIcon.download.view(size: 18).foregroundStyle(Theme.text)
        } content: {
            NoticeText(title: "Burnrate \(release.version) is available", detail: nil)
            if updates.method == .homebrew {
                HStack(spacing: 8) {
                    Text(UpdateService.homebrewCommand)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    CopyButton(value: UpdateService.homebrewCommand, label: "Copy command")
                }
            }
            HStack(spacing: 6) {
                switch updates.method {
                case .inApp: NoticeButton("Update") { updates.install(release) }
                case .manual: NoticeButton("Download") { NSWorkspace.shared.open(release.page) }
                case .homebrew: EmptyView()
                }
                if updates.method != .manual {
                    NoticeButton("What's new") { NSWorkspace.shared.open(release.page) }
                }
            }
        }
    }
}
