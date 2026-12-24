import SwiftUI

/// Card at the top of the popover for stale values, errors and sign-in help.
struct PopoverNotice: View {
    let title: String
    let detail: String?

    var body: some View {
        NoticeCard {
            ThemeIcon.warning.view(size: 18).foregroundStyle(Theme.alarm)
        } content: {
            NoticeText(title: title, detail: detail)
        }
    }
}

/// Shared look of the popover's cards: an icon beside some content.
struct NoticeCard<Icon: View, Content: View>: View {
    @ViewBuilder let icon: Icon
    @ViewBuilder let content: Content

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            icon.frame(width: 18, height: 18)
            VStack(alignment: .leading, spacing: 8) {
                content
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Theme.control, in: RoundedRectangle(cornerRadius: 10))
    }
}

struct NoticeText: View {
    let title: String
    let detail: String?

    var body: some View {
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
    }
}

struct NoticeButton: View {
    let title: String
    let action: () -> Void

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(Theme.track, in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
