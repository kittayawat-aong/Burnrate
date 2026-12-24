import Foundation

/// Formats reset times for the menu bar and popover.
enum TimeFormatter {
    /// "2h 30m", "45m", "3d 4h", or "now".
    static func countdown(to date: Date) -> String {
        let interval = date.timeIntervalSinceNow
        return interval <= 0 ? "now" : length(interval)
    }

    /// "2h 30m", "45m" or "3d 4h" for a length of time.
    static func length(_ interval: TimeInterval) -> String {
        let totalMinutes = Int(interval / 60)
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60

        if hours >= 24 {
            let days = hours / 24
            return "\(days)d \(hours % 24)h"
        }
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        }
        return "\(minutes)m"
    }

    /// Compact, space-free variant for the menu bar: "2h30m", "45m", "3d4h", "now".
    static func compactCountdown(to date: Date) -> String {
        countdown(to: date).replacingOccurrences(of: " ", with: "")
    }

    /// Countdown including seconds: "4m 32s", "58s", "1h 05m 10s", or "now".
    static func countdownWithSeconds(to date: Date) -> String {
        let total = Int(date.timeIntervalSinceNow.rounded())
        if total <= 0 { return "now" }

        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60

        if hours > 0 {
            return String(format: "%dh %02dm %02ds", hours, minutes, seconds)
        }
        if minutes > 0 {
            return String(format: "%dm %02ds", minutes, seconds)
        }
        return "\(seconds)s"
    }

    /// "10:47:05 AM" or "22:47:05".
    static func clockWithSeconds(_ date: Date, use24Hour: Bool = false) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = use24Hour ? "HH:mm:ss" : "h:mm:ss a"
        return formatter.string(from: date)
    }

    /// "Thu, Jul 3, 5:00 AM" or "Thu, Jul 3, 17:00".
    static func resetDate(_ date: Date, use24Hour: Bool = false) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = use24Hour ? "EEE, MMM d, HH:mm" : "EEE, MMM d, h:mm a"
        return formatter.string(from: date)
    }

    /// The shortest unambiguous name for a time: "16:50" today, "Sun 09:00"
    /// within a week, "Jan 3" beyond that.
    static func moment(_ date: Date, use24Hour: Bool, now: Date = Date()) -> String {
        if Calendar.current.isDate(date, inSameDayAs: now) {
            return clock(date, use24Hour: use24Hour)
        }
        let formatter = DateFormatter()
        let isWithinAWeek = abs(date.timeIntervalSince(now)) < 7 * 24 * 3600
        guard isWithinAWeek else {
            formatter.dateFormat = "MMM d"
            return formatter.string(from: date)
        }
        formatter.dateFormat = use24Hour ? "EEE HH:mm" : "EEE h:mm a"
        return formatter.string(from: date)
    }

    /// "10:42 AM" or "22:42".
    static func clock(_ date: Date, use24Hour: Bool = false) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = use24Hour ? "HH:mm" : "h:mm a"
        return formatter.string(from: date)
    }
}
