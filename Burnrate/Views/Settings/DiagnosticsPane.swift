import AppKit
import SwiftUI

/// The activity log, and simulated usage for trying out the display.
struct DiagnosticsPane: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var log = LogService.shared
    @State private var didCopy = false
    @State private var filter: LogCategory?

    private var filteredEntries: [LogEntry] {
        guard let filter else { return log.entries }
        return log.entries.filter { $0.category == filter }
    }

    var body: some View {
        Form {
            Section("Activity log") {
                Picker(selection: $filter) {
                    Text("All categories").tag(LogCategory?.none)
                    ForEach(LogCategory.allCases, id: \.self) { category in
                        Text(category.label).tag(LogCategory?.some(category))
                    }
                } label: {
                    Text("\(filteredEntries.count) of \(log.entries.count) entries")
                        .monospacedDigit()
                }
                entryList
                LabeledContent("Daily, in ~/Library/Logs/Burnrate/") {
                    logButtons
                }
            }

            Section("Try it out") {
                Toggle(isOn: $settings.debugSimulate) {
                    SettingLabel(
                        title: "Simulate usage",
                        detail: "Shows made-up numbers for Claude so you can preview colors and alerts. Real usage is not affected."
                    )
                }
                LabeledContent("Session") {
                    PercentSlider(title: "Simulated session usage", value: $settings.debugSessionPercent, range: 0...100)
                        .frame(width: 280)
                }
                LabeledContent("Weekly") {
                    PercentSlider(title: "Simulated weekly usage", value: $settings.debugWeeklyPercent, range: 0...100)
                        .frame(width: 280)
                }
                LabeledContent {
                    Button("Burn +5%", action: burnMore)
                } label: {
                    SettingLabel(title: "Add to the session", detail: "Also turns simulation on")
                }
            }
        }
        .settingsForm()
    }

    // MARK: - Log

    @ViewBuilder
    private var entryList: some View {
        if filteredEntries.isEmpty {
            VStack(spacing: 6) {
                ThemeIcon.log.view(size: 24)
                Text(log.entries.isEmpty ? "No activity yet" : "No entries in this category")
            }
            .foregroundStyle(Theme.secondaryText)
            .frame(maxWidth: .infinity, minHeight: 150)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(filteredEntries) { entry in
                            LogRow(entry: entry).id(entry.id)
                        }
                    }
                }
                .frame(height: 150)
                .onAppear { scrollToNewest(proxy) }
                .onChange(of: filteredEntries.last?.id) { scrollToNewest(proxy) }
            }
        }
    }

    private func scrollToNewest(_ proxy: ScrollViewProxy) {
        guard let newest = filteredEntries.last else { return }
        proxy.scrollTo(newest.id, anchor: .bottom)
    }

    private var logButtons: some View {
        HStack(spacing: 8) {
            Button(didCopy ? "Copied" : "Copy", action: copyToClipboard)
                .disabled(filteredEntries.isEmpty)
            Button("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([log.logFileURL])
            }
            Button("Clear", role: .destructive) { log.clear() }
                .disabled(log.entries.isEmpty)
        }
    }

    private func copyToClipboard() {
        let lines = filteredEntries.map { entry in
            "\(LogRow.timeFormatter.string(from: entry.timestamp)) [\(entry.category.label)] \(entry.message)"
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)

        didCopy = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { didCopy = false }
    }

    // MARK: - Simulation

    private func burnMore() {
        settings.debugSimulate = true
        settings.debugSessionPercent = min(100, settings.debugSessionPercent + 5)
    }
}
