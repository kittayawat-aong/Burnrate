import AppKit
import SwiftUI

/// Copies a value and shows a check mark for a moment.
struct CopyButton: View {
    let value: String
    /// "Copy IP address"
    let label: String

    @State private var didCopy = false

    var body: some View {
        Button(action: copy) {
            (didCopy ? ThemeIcon.check : ThemeIcon.copy).view(size: 15)
                .foregroundStyle(didCopy ? Theme.live : Theme.secondaryText)
                .frame(width: 26, height: 26)
                .background(Theme.control, in: RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .help(didCopy ? "Copied" : label)
        .accessibilityLabel(didCopy ? "Copied" : label)
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        didCopy = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { didCopy = false }
    }
}
