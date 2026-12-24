import Foundation

/// Turns a window's pace into the sentences shown in the popover.
struct PaceText {
    let window: UsageWindow
    let use24Hour: Bool
    var now = Date()

    /// "On pace", "Runs out around 15:03". Nil when there is no pace to judge.
    var verdict: String? {
        guard let pace = window.pace else { return nil }
        switch pace.verdict {
        case .limitReached: return "Limit reached"
        case .tooEarly: return "Too early to tell"
        case .runsOut(let date):
            return date <= now ? "May have run out already" : "Runs out around \(moment(date))"
        case .tight: return "Tight"
        case .onPace: return "On pace"
        case .plentyLeft: return "Plenty left"
        }
    }

    /// The line under the gauge's verdict.
    var headlineDetail: String {
        guard let resetsAt = window.period.resetsAt else { return "Reset time unknown" }
        if let credits = window.credits, !window.isAlarming {
            return "\(credits), resets \(moment(resetsAt))"
        }

        let reset = "\(moment(resetsAt)), in \(TimeFormatter.countdown(to: resetsAt))"
        guard let pace = window.pace else { return "Resets \(reset)" }
        switch pace.verdict {
        case .limitReached, .tooEarly:
            return "Resets \(reset)"
        case .runsOut(let date):
            return "\(gap(from: date, to: resetsAt)) before the reset at \(moment(resetsAt))"
        case .tight(let projected), .onPace(let projected), .plentyLeft(let projected):
            return "About \(Int(projected.rounded()))% by reset at \(reset)"
        }
    }

    /// The single line under a longer window's bar.
    var rowDetail: String {
        guard let resetsAt = window.period.resetsAt else { return "Reset time unknown" }
        if let credits = window.credits, !window.isAlarming {
            return "\(credits), resets \(moment(resetsAt))"
        }

        let reset = moment(resetsAt)
        guard let pace = window.pace else { return "Resets \(reset)" }
        switch pace.verdict {
        case .limitReached:
            return "Limit reached, resets \(reset)"
        case .tooEarly:
            return "Resets \(reset)"
        case .runsOut(let date) where date <= now:
            return "May have run out already, resets \(reset)"
        case .runsOut(let date):
            return "Runs out \(moment(date)), \(gap(from: date, to: resetsAt)) before reset"
        case .tight(let projected):
            return "Tight: about \(Int(projected.rounded()))% by reset, \(reset)"
        case .onPace(let projected), .plentyLeft(let projected):
            return "About \(Int(projected.rounded()))% by reset, \(reset)"
        }
    }

    private func moment(_ date: Date) -> String {
        TimeFormatter.moment(date, use24Hour: use24Hour, now: now)
    }

    private func gap(from start: Date, to end: Date) -> String {
        TimeFormatter.length(end.timeIntervalSince(start))
    }
}
