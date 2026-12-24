import Foundation
import Combine

/// Result of a refresh, used by the AppDelegate to decide the next poll delay.
enum RefreshOutcome: Equatable {
    case success
    case rateLimited(retryAfter: TimeInterval?)
    case tokenExpired
    case error
}

@MainActor
final class UsageViewModel: ObservableObject {
    @Published private(set) var session: UsagePeriod?
    @Published private(set) var weekly: UsagePeriod?
    /// Model/surface-scoped limits from the response's `limits` array (e.g.
    /// a temporary per-model weekly cap). Empty whenever the API stops
    /// returning them — the popover rows disappear with them. Not persisted
    /// in UsageCache, so they also stay hidden until the first live fetch.
    @Published private(set) var scopedLimits: [ScopedUsage] = []
    @Published private(set) var tokenSummary: TokenSummary?
    @Published private(set) var account: AccountInfo?
    @Published private(set) var lastUpdated: Date?
    @Published private(set) var nextUpdate: Date?
    @Published private(set) var errorMessage: String?
    @Published private(set) var isLoading = false
    /// True when only the user signing in to Claude Code again can fix the error.
    @Published private(set) var isSignInRequired = false
    @Published private(set) var codexLimits: [CodexUsageLimit] = []
    @Published private(set) var codexAccount: CodexAccountInfo?
    @Published private(set) var codexLastUpdated: Date?
    @Published private(set) var codexErrorMessage: String?
    @Published private(set) var isCodexLoading = false
    @Published private(set) var glmLimits: [GLMUsageLimit] = []
    @Published private(set) var glmPlan: String?
    @Published private(set) var glmModels: [GLMModelUsage] = []
    @Published private(set) var glmTotalTokens = 0
    @Published private(set) var glmLastUpdated: Date?
    @Published private(set) var glmErrorMessage: String?
    @Published private(set) var isGLMLoading = false

    var isAnyLoading: Bool { isLoading || isCodexLoading || isGLMLoading }

    /// Called after any state change so AppKit (status item) can redraw.
    var onUpdate: (() -> Void)?

    init() {
        // Restore the last successful fetch so something shows immediately,
        // even before the first (or a failing) network call.
        if let cached = UsageCache.load() {
            session = UsagePeriod(
                utilization: cached.sessionUtilization,
                resetsAt: cached.sessionResetsAt,
                duration: UsagePeriod.claudeSessionDuration
            )
            weekly = UsagePeriod(
                utilization: cached.weeklyUtilization,
                resetsAt: cached.weeklyResetsAt,
                duration: UsagePeriod.claudeWeeklyDuration
            )
            lastUpdated = cached.lastUpdated
        }
        if let cached = CodexUsageCache.load() {
            codexLimits = cached.snapshot.limits
            codexAccount = cached.snapshot.account
            codexLastUpdated = cached.lastUpdated
        }
        if let cached = GLMUsageCache.load() {
            glmLimits = cached.snapshot.limits
            glmPlan = cached.snapshot.plan
            glmModels = cached.snapshot.tokensLast24h
            glmTotalTokens = cached.snapshot.totalTokensLast24h
            glmLastUpdated = cached.lastUpdated
        }
    }

    // MARK: - Display values (apply the debug simulation override if enabled)

    var effectiveSession: UsagePeriod? {
        debugApplied(
            session,
            percent: AppSettings.shared.debugSessionPercent,
            duration: UsagePeriod.claudeSessionDuration
        )
    }

    var effectiveWeekly: UsagePeriod? {
        debugApplied(
            weekly,
            percent: AppSettings.shared.debugWeeklyPercent,
            duration: UsagePeriod.claudeWeeklyDuration
        )
    }

    private func debugApplied(_ period: UsagePeriod?, percent: Double, duration: TimeInterval) -> UsagePeriod? {
        guard AppSettings.shared.debugSimulate else { return period }
        let resets = period?.resetsAt ?? Date().addingTimeInterval(2 * 3600)
        return UsagePeriod(utilization: percent, resetsAt: resets, duration: duration)
    }

    /// Set by the AppDelegate when it schedules the next poll.
    func setNextUpdate(_ date: Date) {
        nextUpdate = date
    }

    /// Forces observing views to re-render (used to tick live countdowns).
    func tick() {
        objectWillChange.send()
    }

    // The resetsAt date of the period we last sent a threshold alert for.
    // Nil = no alert sent yet. Changes to a new date when the period resets,
    // which automatically allows a fresh alert for the new period.
    private var notifiedSessionPeriod: Date?
    private var notifiedWeeklyPeriod: Date?
    private var notifiedCodexPeriods: [String: Date] = [:]
    private var notifiedGLMPeriods: [String: Date] = [:]
    private let runOutAlerts = RunOutAlertTracker()

    // Set when a refresh ends in .tokenExpired: the Keychain item's
    // modification date at that moment. While the item stays unchanged a
    // re-login hasn't happened, so subsequent polls skip the network
    // entirely (the fetch would just 401 again) instead of burning requests
    // toward a 429. Cleared as soon as the item changes.
    private var isAwaitingRelogin = false
    private var expiredItemDate: Date?

    // Automatic token renewal is attempted at most once per interval, so a
    // failing CLI (offline, logged out) can't be run on every poll.
    private var lastRenewalAttempt: Date?
    // Set when the CLI says the login itself is past its hard time limit:
    // renewing is pointless until the user signs in again (Keychain item changes).
    private var loginNeedsReauth = false
    private static let renewalRetryInterval: TimeInterval = 60 * 60

    /// - Parameter includesTokens: false for the frequent live refreshes,
    ///   because adding up today's transcripts can take seconds.
    func refresh(includesTokens: Bool = true) async -> RefreshOutcome {
        if isAwaitingRelogin {
            let itemUnchanged = Self.sameItemDate(KeychainService.itemModificationDate(), expiredItemDate)
            guard !itemUnchanged || canAttemptRenewal else {
                LogService.shared.log(.debug, .polling, "Still awaiting re-login — Keychain item unchanged, skipping fetch")
                return .tokenExpired
            }
            LogService.shared.log(.info, .polling, itemUnchanged
                ? "Token still expired — trying to renew it again"
                : "Keychain item changed since token expired — resuming fetches")
            isAwaitingRelogin = false
            expiredItemDate = nil
            if !itemUnchanged { loginNeedsReauth = false }
        }

        LogService.shared.log(.info, .polling, "Refresh started")
        isLoading = true
        notifyUpdate()
        defer {
            isLoading = false
            notifyUpdate()
        }

        if account == nil {
            account = AccountService.loadAccount()
        }

        do {
            // Whether re-login is actually required is decided by the /usage
            // call's 401 response below, not a locally-computed expiry —
            // reading "Claude Code-credentials" can fail transiently even
            // when the token is still valid. The token's own expiresAt is
            // still honored the other way around: a token past it is certain
            // to 401, so it's never sent (see below) — overnight, those
            // doomed requests are what accumulate into a server-side 429.
            var (credentials, source) = try KeychainService.loadCredentials()

            if credentials.isExpired {
                let itemDate = KeychainService.itemModificationDate()
                if !Self.sameItemDate(itemDate, credentials.sourceModificationDate) {
                    // Claude Code rotated the token since this copy was read
                    // — a live read picks up the newer one. In a dark wake
                    // this read fails with "no UI possible" and the error
                    // falls through to the generic catch, still without
                    // having burned an API request.
                    LogService.shared.log(.warning, .keychain, "Cached token is past its expiry but the Keychain item has changed — retrying with a live read")
                    credentials = try KeychainService.retryLiveRead()
                    source = .live
                }
                if credentials.isExpired, canAttemptRenewal, await renewToken() {
                    credentials = try KeychainService.retryLiveRead()
                    source = .live
                }
                if credentials.isExpired {
                    LogService.shared.log(.warning, .polling, "Token expired \(Self.describeAge(of: credentials.expiresAt)) and the Keychain has nothing newer — skipping fetch until Claude Code refreshes it")
                    errorMessage = loginNeedsReauth
                        ? "Claude Code login expired\nRun “claude auth login” in Terminal to sign in again — Burnrate will pick it up automatically."
                        : "Claude token expired\nIt refreshes automatically the next time Claude Code runs — Burnrate will pick it up."
                    isSignInRequired = loginNeedsReauth
                    isAwaitingRelogin = true
                    expiredItemDate = KeychainService.itemModificationDate()
                    return .tokenExpired
                }
            }

            // Capture old reset dates before overwriting.
            let prevSessionResetsAt = session?.resetsAt
            let prevWeeklyResetsAt  = weekly?.resetsAt

            let (usage, credentialNote) = try await fetchUsageResilient(credentials: credentials, source: source)
            session = usage.session
            weekly  = usage.weekly
            scopedLimits = usage.scopedLimits
            lastUpdated = Date()
            errorMessage = nil
            isSignInRequired = false

            UsageCache.save(session: usage.session, weekly: usage.weekly, lastUpdated: lastUpdated!)
            if includesTokens || tokenSummary == nil {
                tokenSummary = JournalService.summarize()
            }

            // Detect period resets (new resetsAt is meaningfully later than the old one).
            if periodDidReset(prev: prevSessionResetsAt, next: usage.session.resetsAt) {
                notifiedSessionPeriod = nil
                sendResetNotification(
                    title: "Session reset",
                    body: "Your 5-hour Claude session has reset — you're back to 0%."
                )
            }
            if periodDidReset(prev: prevWeeklyResetsAt, next: usage.weekly.resetsAt) {
                notifiedWeeklyPeriod = nil
                sendResetNotification(
                    title: "Weekly reset",
                    body: "Your 7-day Claude usage has reset — you're back to 0%."
                )
            }

            runThresholdCheck()
            runRunOutCheck(for: .claude)
            LogService.shared.log(.info, .polling, "Refresh succeeded (\(credentialNote) credentials) — session \(Int(usage.session.utilization))%, weekly \(Int(usage.weekly.utilization))%")
            return .success
        } catch UsageAPIError.rateLimited(let retryAfter) {
            errorMessage = "Anthropic is rate limiting requests"
            LogService.shared.log(.warning, .polling, "Refresh rate limited — backing off")
            return .rateLimited(retryAfter: retryAfter)
        } catch UsageAPIError.unauthorized {
            errorMessage = "Claude Code login expired\nRun “claude” in Terminal to log in again — Burnrate will pick up the new session automatically."
            LogService.shared.log(.error, .polling, "Refresh unauthorized — re-login required; pausing fetches until the Keychain item changes")
            isSignInRequired = true
            isAwaitingRelogin = true
            expiredItemDate = KeychainService.itemModificationDate()
            return .tokenExpired
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            LogService.shared.log(.error, .polling, "Refresh failed: \(errorMessage ?? "unknown error")")
            return .error
        }
    }

    /// Refreshes Codex independently from Claude. The local app-server owns
    /// authentication, so Burnrate never reads or refreshes Codex tokens.
    func refreshCodex() async -> Bool {
        isCodexLoading = true
        notifyUpdate()
        defer {
            isCodexLoading = false
            notifyUpdate()
        }

        do {
            let previous = Dictionary(uniqueKeysWithValues: codexLimits.map { ($0.id, $0.period.resetsAt) })
            let snapshot = try await CodexUsageService.fetch()
            codexLimits = snapshot.limits
            codexAccount = snapshot.account
            codexLastUpdated = Date()
            codexErrorMessage = snapshot.limits.isEmpty ? "Codex returned no active usage windows" : nil
            CodexUsageCache.save(snapshot, lastUpdated: codexLastUpdated!)

            for limit in snapshot.limits {
                if periodDidReset(prev: previous[limit.id] ?? nil, next: limit.period.resetsAt) {
                    notifiedCodexPeriods[limit.id] = nil
                    sendResetNotification(
                        title: "Codex usage reset",
                        body: "\(limit.label) has reset — you're back to 0%."
                    )
                }
            }
            runCodexThresholdCheck()
            runRunOutCheck(for: .codex)
            LogService.shared.log(.info, .polling, "Codex refresh succeeded — \(snapshot.limits.count) usage window(s)")
            return true
        } catch {
            codexErrorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            LogService.shared.log(.error, .polling, "Codex refresh failed: \(codexErrorMessage ?? "unknown error")")
            return false
        }
    }

    /// Refreshes GLM (z.ai coding plan) independently. The API key is
    /// borrowed read-only from opencode's auth.json; Burnrate never rotates
    /// or writes it back.
    func refreshGLM() async -> Bool {
        isGLMLoading = true
        notifyUpdate()
        defer {
            isGLMLoading = false
            notifyUpdate()
        }

        do {
            let previous = Dictionary(uniqueKeysWithValues: glmLimits.map { ($0.id, $0.period.resetsAt) })
            let snapshot = try await GLMUsageService.fetch()
            glmLimits = snapshot.limits
            glmPlan = snapshot.plan
            glmModels = snapshot.tokensLast24h
            glmTotalTokens = snapshot.totalTokensLast24h
            glmLastUpdated = Date()
            glmErrorMessage = nil
            GLMUsageCache.save(snapshot, lastUpdated: glmLastUpdated!)

            for limit in snapshot.limits {
                if periodDidReset(prev: previous[limit.id] ?? nil, next: limit.period.resetsAt) {
                    notifiedGLMPeriods[limit.id] = nil
                    sendResetNotification(
                        title: "GLM usage reset",
                        body: "\(limit.label) has reset — you're back to 0%."
                    )
                }
            }
            runGLMThresholdCheck()
            runRunOutCheck(for: .glm)
            LogService.shared.log(.info, .polling, "GLM refresh succeeded — \(snapshot.limits.map { "\($0.label) \(Int($0.period.utilization))%" }.joined(separator: ", "))")
            return true
        } catch {
            glmErrorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            LogService.shared.log(.error, .glm, "GLM refresh failed: \(glmErrorMessage ?? "unknown error")")
            return false
        }
    }

    private func notifyUpdate() {
        onUpdate?()
    }

    private var canAttemptRenewal: Bool {
        guard AppSettings.shared.claudeAutoRenewToken, !loginNeedsReauth else { return false }
        guard let lastRenewalAttempt else { return true }
        return Date().timeIntervalSince(lastRenewalAttempt) >= Self.renewalRetryInterval
    }

    /// Has the Claude Code CLI renew its own token. Returns false (and logs
    /// why) if that failed, leaving the "token expired" message in place.
    private func renewToken() async -> Bool {
        // Recorded before awaiting so an overlapping poll doesn't start a
        // second CLI run.
        lastRenewalAttempt = Date()
        LogService.shared.log(.info, .polling, "Token expired — asking Claude Code to renew it")
        do {
            try await ClaudeTokenRenewalService.renew()
            LogService.shared.log(.info, .polling, "Claude Code renewed the token")
            return true
        } catch {
            if case ClaudeTokenRenewalError.loginExpired = error { loginNeedsReauth = true }
            LogService.shared.log(.error, .polling, "Token renewal failed: \(error.localizedDescription)")
            return false
        }
    }

    /// Fetches usage, retrying once on a 401 when the rejection is plausibly
    /// our own staleness: cache-sourced credentials go stale whenever Claude
    /// Code rotates its token. The Keychain item's modification date —
    /// readable without triggering the macOS access prompt — decides whether
    /// a live re-read (which *can* prompt) is worth it: an unchanged item
    /// means a re-read would return the exact token that was just rejected.
    ///
    /// Burnrate deliberately never calls the OAuth token-refresh endpoint.
    /// Refresh tokens are single-use (the server rotates them), so consuming
    /// the CLI's refresh token invalidates the copy the CLI still holds and
    /// forces the CLI itself into a re-login. A genuinely expired token is
    /// fixed by running `claude`; see the `.tokenExpired` handling in
    /// `refresh()` for how polling pauses until that happens.
    private func fetchUsageResilient(credentials: OAuthCredentials, source: CredentialsSource) async throws -> (usage: UsageResponse, note: String) {
        do {
            let usage = try await UsageAPIService.fetchUsage(accessToken: credentials.accessToken)
            return (usage, source == .live ? "live" : "cached")
        } catch UsageAPIError.unauthorized {
            guard source == .cache else { throw UsageAPIError.unauthorized }

            let itemDate = KeychainService.itemModificationDate()
            if Self.sameItemDate(itemDate, credentials.sourceModificationDate) {
                LogService.shared.log(.warning, .keychain, "Cached credentials rejected (401) and the Keychain item is unchanged — token is genuinely expired")
                throw UsageAPIError.unauthorized
            }

            LogService.shared.log(.warning, .keychain, "Cached credentials rejected (401) but the Keychain item has changed — retrying with a live read")
            let latest = try KeychainService.retryLiveRead()
            let usage = try await UsageAPIService.fetchUsage(accessToken: latest.accessToken)
            return (usage, "cached, retried live")
        }
    }

    /// "5 min ago" / "moments ago" for the expired-token log line.
    private static func describeAge(of date: Date?) -> String {
        guard let date else { return "at an unknown time" }
        let minutes = Int(-date.timeIntervalSinceNow / 60)
        return minutes < 1 ? "moments ago" : "\(minutes) min ago"
    }

    /// Keychain modification dates survive a JSON round-trip through the
    /// credentials cache, but compare with a small tolerance rather than
    /// exact equality to be safe against sub-second encoding drift.
    private static func sameItemDate(_ a: Date?, _ b: Date?) -> Bool {
        switch (a, b) {
        case (nil, nil): return true
        case let (a?, b?): return abs(a.timeIntervalSince(b)) < 1
        default: return false
        }
    }

    // MARK: - Reset and run-out notifications

    private func sendResetNotification(title: String, body: String) {
        guard AppSettings.shared.notifyOnReset else {
            LogService.shared.log(.debug, .notification, "\"\(title)\" not sent, reset alerts are off")
            return
        }
        NotificationService.send(title: title, body: body)
    }

    /// Warns when a window will be used up before it resets. Call only after a
    /// successful fetch, so every reading counted is a new one.
    private func runRunOutCheck(for provider: MenuBarProvider) {
        let settings = AppSettings.shared
        // The tracker still counts readings while alerts are off, so turning
        // them on doesn't start from zero.
        let windows = runOutAlerts.windowsToWarn(in: usage(for: provider))
        guard settings.notifyRunOutEarly else { return }

        for window in windows {
            guard let runsOutAt = window.pace?.runsOutAt, let resetsAt = window.period.resetsAt else { continue }
            let time = TimeFormatter.moment(runsOutAt, use24Hour: settings.use24HourClock)
            let gap = TimeFormatter.length(resetsAt.timeIntervalSince(runsOutAt))
            NotificationService.send(
                title: "\(provider.title) will run out early",
                body: "\(window.title): \(Int(window.period.utilization))% used. At this rate it runs out around \(time), \(gap) before the reset."
            )
        }
    }

    // MARK: - Threshold notifications

    /// Fires a threshold alert at most once per usage period (identified by resetsAt).
    /// Call only after a successful fetch — not on every settings change.
    func runThresholdCheck() {
        let settings = AppSettings.shared
        guard settings.notifyEnabled else { return }

        checkThreshold(
            window: "Session (5h)",
            period: effectiveSession,
            notifiedPeriod: &notifiedSessionPeriod
        )
        checkThreshold(
            window: "Weekly (7d)",
            period: effectiveWeekly,
            notifiedPeriod: &notifiedWeeklyPeriod
        )
        runCodexThresholdCheck()
        runGLMThresholdCheck()
    }

    private func runCodexThresholdCheck() {
        let settings = AppSettings.shared
        guard settings.notifyEnabled, settings.codexEnabled else { return }

        for limit in codexLimits {
            guard limit.period.utilization >= settings.notifyThreshold else { continue }
            let raw = limit.period.resetsAt ?? .distantFuture
            let periodKey = Date(timeIntervalSinceReferenceDate:
                (raw.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)
            guard !isSamePeriod(notifiedCodexPeriods[limit.id], periodKey) else { continue }

            NotificationService.send(
                title: "Codex usage high",
                body: "\(limit.label) is at \(Int(limit.period.utilization))%."
            )
            notifiedCodexPeriods[limit.id] = periodKey
        }
    }

    private func runGLMThresholdCheck() {
        let settings = AppSettings.shared
        guard settings.notifyEnabled, settings.glmEnabled else { return }

        for limit in glmLimits {
            guard limit.period.utilization >= settings.notifyThreshold else { continue }
            let raw = limit.period.resetsAt ?? .distantFuture
            let periodKey = Date(timeIntervalSinceReferenceDate:
                (raw.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)
            guard !isSamePeriod(notifiedGLMPeriods[limit.id], periodKey) else { continue }

            NotificationService.send(
                title: "GLM usage high",
                body: "\(limit.label) is at \(Int(limit.period.utilization))%."
            )
            notifiedGLMPeriods[limit.id] = periodKey
        }
    }

    private func checkThreshold(window: String, period: UsagePeriod?, notifiedPeriod: inout Date?) {
        let settings = AppSettings.shared
        guard let utilization = period?.utilization,
              utilization >= settings.notifyThreshold else { return }

        // Truncate to the minute so sub-second API timestamp drift doesn't
        // make the same period look like a new one on every poll.
        let raw = period?.resetsAt ?? .distantFuture
        let periodKey = Date(timeIntervalSinceReferenceDate:
            (raw.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)
        guard !isSamePeriod(notifiedPeriod, periodKey) else { return }

        NotificationService.send(
            title: "Claude usage high",
            body: "\(window) is at \(Int(utilization))%."
        )
        notifiedPeriod = periodKey
    }

    /// True when `notified` and `current` are the same usage period.
    ///
    /// The API's `resetsAt` jitters by under a second across polls (e.g. 22:00:00
    /// vs 21:59:59.52), which can straddle a minute boundary, so exact or
    /// minute-truncated equality produced a "new period" and repeat alerts.
    /// A real new period differs by hours/days, so a few minutes of tolerance is safe.
    private func isSamePeriod(_ notified: Date?, _ current: Date) -> Bool {
        guard let notified else { return false }
        let tolerance: TimeInterval = 5 * 60
        return abs(notified.timeIntervalSince(current)) < tolerance
    }

    /// Returns true when the period has rolled over to a new window.
    ///
    /// A window with no usage yet (0%) gets its `resetsAt` re-estimated as
    /// "now + full window duration" on every poll by some backends (observed
    /// on Codex's account/rateLimits/read), so it drifts forward each call
    /// without an actual reset happening. Requiring the previous deadline to
    /// have already passed filters that drift out while still catching a
    /// genuine reset, which by definition only becomes visible after its
    /// `resetsAt` has elapsed.
    private func periodDidReset(prev: Date?, next: Date?) -> Bool {
        guard let prev, let next else { return false }
        guard prev <= Date().addingTimeInterval(60) else { return false }
        return next.timeIntervalSince(prev) > 60
    }
}
