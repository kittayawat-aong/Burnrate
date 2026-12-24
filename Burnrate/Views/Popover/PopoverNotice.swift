import SwiftUI

/// Card at the top of the popover for stale values, errors and sign-in help.
struct PopoverNotice: View {
    let title: String
    let detail: String?

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ThemeIcon.warning.view(size: 18)
                .foregroundStyle(Theme.alarm)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                if let detail, !detail.isEmpty {
                    Text(detail)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.secondaryText)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Theme.control, in: RoundedRectangle(cornerRadius: 10))
    }
}
