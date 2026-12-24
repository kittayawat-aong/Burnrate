import SwiftUI

/// Small caption-style footer text shared across the Settings panes.
func captionFooter(_ text: String) -> some View {
    Text(text)
        .font(.system(size: 12))
        .foregroundStyle(Theme.secondaryText)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
}

/// A setting's name with an optional explanation under it.
struct SettingLabel: View {
    let title: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
            if let detail {
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Slider with its percentage beside it.
struct PercentSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    /// Leave out for a smooth slider without tick marks.
    var step: Double?

    var body: some View {
        HStack(spacing: 12) {
            slider.labelsHidden()
            Text("\(Int(value))%")
                .monospacedDigit()
                .frame(width: 40, alignment: .trailing)
        }
    }

    @ViewBuilder
    private var slider: some View {
        if let step {
            Slider(value: $value, in: range, step: step) { Text(title) }
        } else {
            Slider(value: $value, in: range) { Text(title) }
        }
    }
}

extension View {
    /// Shared look of every Settings form.
    func settingsForm() -> some View {
        formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .font(.system(size: 13))
    }
}
