import AppKit
import SwiftUI

/// SwiftUI content shown inside the NSPopover: one AI at a time, the one in
/// focus. The header and footer live in extensions under Views/Popover/.
struct UsagePopover: View {
    @ObservedObject var viewModel: UsageViewModel
    @ObservedObject var settings: AppSettings
    @ObservedObject var caffeinate = CaffeinateService.shared

    var onRefresh: () -> Void
    var onOpenSettings: () -> Void
    var onQuit: () -> Void

    var usage: ProviderUsage { viewModel.usage(for: settings.menuBarProvider) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            UpdateNotice(updates: .shared)
            notice
            content
            limitResetLink
            if settings.networkIconStyle == .inline {
                separated { NetworkSection(network: .shared, speed: .shared) }
            }
            footer
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .frame(width: 340)
        .foregroundStyle(Theme.text)
        .background(Theme.surface)
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if let headline = usage.headline {
            UsageHero(window: headline, provider: usage.provider, use24Hour: settings.use24HourClock)
            if settings.popoverShowWeekly {
                ForEach(usage.longerWindows) { window in
                    UsageWindowRow(window: window, provider: usage.provider, use24Hour: settings.use24HourClock)
                }
            }
        } else if usage.errorMessage == nil {
            waitingForFirstUpdate
        }

        if settings.popoverShowTokens, let tokens = usage.tokens {
            separated { tokenLine(tokens) }
        }
        if settings.popoverShowAccount, !usage.accountRows.isEmpty {
            separated { accountLines }
        }
    }

    private var waitingForFirstUpdate: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("Checking \(usage.provider.title) usage")
                .font(.system(size: 13))
                .foregroundStyle(Theme.secondaryText)
        }
        .frame(maxWidth: .infinity, minHeight: 120)
    }

    private func tokenLine(_ tokens: TokenUsageLine) -> some View {
        LabeledLine(label: tokens.title, value: Self.compactNumber(tokens.total))
            .font(.system(size: 13))
            .help(tokens.breakdown.map { "\($0.label): \($0.value.formatted())" }.joined(separator: "\n"))
    }

    private var accountLines: some View {
        VStack(spacing: 5) {
            ForEach(usage.accountRows, id: \.label) { row in
                LabeledLine(label: row.label, value: row.value)
            }
        }
        .font(.system(size: 12))
    }

    private func separated<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 11) {
            Theme.line.frame(height: 1)
            content()
        }
    }

    private static func compactNumber(_ value: Int) -> String {
        value.formatted(.number.notation(.compactName).precision(.significantDigits(1...3)))
    }

    // MARK: - Limit reset

    /// Anthropic only tells its own apps whether a reset is available, so this
    /// leads to the page that does. Shown when it is worth a look.
    @ViewBuilder
    private var limitResetLink: some View {
        if usage.provider == .claude, usage.windows.contains(where: \.isAlarming) {
            HStack(spacing: 8) {
                Text("Have a limit reset?")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.secondaryText)
                Spacer(minLength: 0)
                NoticeButton("Check in Claude") { NSWorkspace.shared.open(ClaudeLinks.usage) }
            }
        }
    }

    // MARK: - Notice

    @ViewBuilder
    private var notice: some View {
        if let message = usage.errorMessage {
            PopoverNotice(title: noticeTitle(message), detail: noticeDetail(message))
        }
    }

    /// Error messages may carry a second line with instructions, such as how
    /// to sign in again.
    private func splitMessage(_ message: String) -> (title: String, detail: String?) {
        guard let newline = message.firstIndex(of: "\n") else { return (message, nil) }
        let detail = message[message.index(after: newline)...]
        return (String(message[..<newline]), String(detail))
    }

    private func noticeTitle(_ message: String) -> String {
        guard usage.isStale, !usage.needsSignIn, let updated = usage.lastUpdated else {
            return splitMessage(message).title
        }
        return "Showing values from \(clock(updated))"
    }

    private func noticeDetail(_ message: String) -> String? {
        let (title, detail) = splitMessage(message)
        if usage.needsSignIn { return detail }

        var sentences: [String] = []
        if usage.isStale { sentences.append(title) }
        if let detail { sentences.append(detail) }
        if let next = viewModel.nextUpdate, next > Date() {
            sentences.append("Next try at \(clock(next)).")
        }
        return sentences
            .map { $0.hasSuffix(".") ? $0 : $0 + "." }
            .joined(separator: " ")
    }

    func clock(_ date: Date) -> String {
        TimeFormatter.clock(date, use24Hour: settings.use24HourClock)
    }
}

/// A label on the left and its value on the right.
struct LabeledLine: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .foregroundStyle(Theme.secondaryText)
            Spacer(minLength: 0)
            Text(value)
                .fontWeight(.semibold)
                .monospacedDigit()
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }
}
