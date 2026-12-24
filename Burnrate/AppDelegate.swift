import AppKit
import SwiftUI
import Combine
import UserNotifications

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var popover: PopoverPresenter?
    private let viewModel = UsageViewModel()
    private let settings = AppSettings.shared

    private var pollTimer: Timer?
    private var displayTimer: Timer?
    private var popoverTickTimer: Timer?
    private var resetTimer: Timer?
    private var cancellables = Set<AnyCancellable>()
    /// Present only while the network icon style is `.separate`.
    private var networkStatusItem: NetworkStatusItemController?
    private var settingsWindow: NSWindow?
    /// AIs that were tracked when settings last changed, to notice new ones.
    private var trackedProviders: Set<MenuBarProvider> = []

    /// True while the display is off (manual display sleep, full system
    /// sleep, or a dark wake — which by definition never turns the screen
    /// back on). Used to skip poll() entirely rather than attempt a fetch
    /// that's likely to hit a Keychain "no UI possible" failure.
    private var isDisplayAsleep = false

    /// Set when a scheduled poll fired while the display was asleep and was
    /// skipped, so the data can refresh immediately on display wake instead
    /// of waiting out the rest of the poll interval.
    private var didSkipPollWhileAsleep = false

    /// Normal poll interval, from user settings (clamped to a sane minimum).
    private var normalInterval: TimeInterval { TimeInterval(max(1, settings.pollIntervalMinutes) * 60) }
    private let backoffInterval: TimeInterval = 10 * 60 // fallback on 429 when the server gives no Retry-After
    private let maxBackoffInterval: TimeInterval = 60 * 60 // never wait longer than this, however large Retry-After is
    private var isRefreshing = false

    /// Follows Claude Code between regular polls.
    private var activityMonitor: ClaudeActivityMonitor?
    private var livePolicy = LiveRefreshPolicy()
    private var liveTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        LogService.shared.log(.info, .ui, "App launched (\(AppInfo.version))")

        // Menu-bar-only agent: no Dock icon, even if Info.plist isn't set.
        NSApp.setActivationPolicy(.accessory)

        setupStatusItem()
        setupPopover()
        trackedProviders = settings.trackedProviders

        viewModel.onUpdate = { [weak self] in
            self?.updateStatusItem()
        }

        // Show notifications even while Burnrate is the active app, then ask
        // for permission up front.
        UNUserNotificationCenter.current().delegate = self
        NotificationService.requestAuthorization()

        // React to display/preference changes: redraw the menu bar and
        // re-evaluate notification thresholds (so the debug simulator alerts).
        settings.objectWillChange
            .sink { [weak self] in
                DispatchQueue.main.async {
                    self?.updateStatusItem()
                    self?.refreshNewlyTrackedProviders()
                }
            }
            .store(in: &cancellables)

        CaffeinateService.shared.objectWillChange
            .sink { [weak self] in
                DispatchQueue.main.async { self?.updateStatusItem() }
            }
            .store(in: &cancellables)

        NetworkMonitorService.shared.objectWillChange
            .sink { [weak self] in
                DispatchQueue.main.async { self?.updateStatusItem() }
            }
            .store(in: &cancellables)
        NetworkMonitorService.shared.start()

        updateStatusItem()
        poll() // initial fetch (also schedules the next poll)
        startDisplayTimer()
        startFollowingClaudeCode()
        UpdateController.shared.start()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersDidChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(didWakeFromSleep),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(screensDidSleep),
            name: NSWorkspace.screensDidSleepNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(screensDidWake),
            name: NSWorkspace.screensDidWakeNotification,
            object: nil
        )
    }

    func applicationWillTerminate(_ notification: Notification) {
        LogService.shared.log(.info, .ui, "App terminating")
        pollTimer?.invalidate()
        displayTimer?.invalidate()
        popoverTickTimer?.invalidate()
        resetTimer?.invalidate()
        liveTimer?.invalidate()
        activityMonitor?.stop()
        UpdateController.shared.stop()
        CaffeinateService.shared.stop()
        NetworkMonitorService.shared.stop()
    }

    @objc private func didWakeFromSleep() {
        LogService.shared.log(.info, .polling, "Woke from sleep — refreshing immediately")
        // Cancel whatever stale timer remained and fetch immediately.
        pollTimer?.invalidate()
        poll()
    }

    @objc private func screenParametersDidChange() {
        updateStatusItem()
    }

    @objc private func screensDidSleep() {
        isDisplayAsleep = true
        LogService.shared.log(.debug, .polling, "Display asleep — polls will be skipped until wake")
    }

    @objc private func screensDidWake() {
        isDisplayAsleep = false
        if didSkipPollWhileAsleep {
            LogService.shared.log(.info, .polling, "Display woke — running the poll that was skipped during display sleep")
            pollTimer?.invalidate()
            poll()
        } else {
            LogService.shared.log(.debug, .polling, "Display woke")
        }
    }

    /// Re-renders the menu bar every minute so the reset countdown ticks down
    /// between network polls (cheap — no fetch).
    private func startDisplayTimer() {
        displayTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.updateStatusItem()
            }
        }
    }

    // MARK: - Setup

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.imagePosition = .imageLeading
            button.imageHugsTitle = true
            button.title = "…"
            button.target = self
            button.action = #selector(togglePopover(_:))
        }
    }

    private func setupPopover() {
        let content = UsagePopover(
            viewModel: viewModel,
            settings: settings,
            onRefresh: { [weak self] in self?.poll() },
            onOpenSettings: { [weak self] in self?.openSettings() },
            onQuit: { NSApp.terminate(nil) }
        )
        popover = PopoverPresenter(
            content: content,
            onOpen: { [weak self] in self?.popoverDidOpen() },
            onClose: { [weak self] in self?.popoverDidClose() }
        )
    }

    // MARK: - Status item rendering

    /// Screens narrower than this (in points) get the compact menu bar.
    /// MacBook built-in displays are 1280-1728pt wide; external monitors are
    /// typically 1920pt or more.
    private static let compactScreenWidth: CGFloat = 1600

    /// True when the status item sits on a small screen and the user has
    /// auto-compact enabled.
    private var isCompactMenuBar: Bool {
        guard settings.menuBarAutoCompact else { return false }
        guard let screen = statusItem.button?.window?.screen ?? NSScreen.main else { return false }
        return screen.frame.width < Self.compactScreenWidth
    }

    private func updateStatusItem() {
        guard let button = statusItem.button else { return }
        let status = MenuBarStatus(
            usage: viewModel.usage(for: settings.menuBarProvider),
            settings: settings,
            isCompact: isCompactMenuBar,
            isLoading: viewModel.isAnyLoading,
            isKeepAwakeOn: CaffeinateService.shared.isActive,
            connection: NetworkMonitorService.shared.connection
        )
        button.image = MenuBarRenderer.gaugeImage(for: status)
        button.attributedTitle = MenuBarRenderer.title(for: status)
        applyNetworkIconStyle()
        button.toolTip = tooltip()
    }

    /// Creates or removes the separate Wi-Fi / LAN menu bar icon to match
    /// the current setting, and samples speed only while an icon is shown.
    private func applyNetworkIconStyle() {
        if settings.networkIconStyle == .off {
            NetworkSpeedMonitor.shared.stop()
        } else {
            NetworkSpeedMonitor.shared.start()
        }

        let wantsSeparate = settings.networkIconStyle == .separate
        if wantsSeparate, networkStatusItem == nil {
            networkStatusItem = NetworkStatusItemController(
                onOpenSettings: { [weak self] in self?.openSettings() },
                onQuit: { NSApp.terminate(nil) }
            )
        } else if !wantsSeparate, let existing = networkStatusItem {
            existing.remove()
            networkStatusItem = nil
        }
    }

    private func tooltip() -> String {
        var lines = ["Burnrate — AI coding usage"]
        if settings.claudeEnabled, let s = viewModel.session {
            lines.append("Session (5h): \(Int(s.utilization))%")
        }
        if settings.claudeEnabled, let w = viewModel.weekly {
            lines.append("Weekly (7d): \(Int(w.utilization))%")
        }
        if settings.codexEnabled {
            for limit in viewModel.codexLimits {
                lines.append("Codex \(limit.label): \(Int(limit.period.utilization))%")
            }
        }
        if settings.glmEnabled {
            for limit in viewModel.glmLimits {
                lines.append("GLM \(limit.label): \(Int(limit.period.utilization))%")
            }
        }
        if CaffeinateService.shared.isActive {
            if let end = CaffeinateService.shared.endsAt {
                lines.append("Keep awake until \(TimeFormatter.clock(end, use24Hour: settings.use24HourClock))")
            } else {
                lines.append("Keep awake on")
            }
        }
        if settings.claudeEnabled, let error = viewModel.errorMessage {
            lines.append(error)
        }
        if settings.codexEnabled, let error = viewModel.codexErrorMessage {
            lines.append(error)
        }
        if settings.glmEnabled, let error = viewModel.glmErrorMessage {
            lines.append(error)
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Popover

    @objc private func togglePopover(_ sender: Any?) {
        guard let button = statusItem.button else { return }
        popover?.toggle(from: button)
    }

    private func popoverDidOpen() {
        LogService.shared.log(.debug, .ui, "Popover shown")
        // With a separate icon, the network card handles this itself.
        if settings.networkIconStyle == .inline {
            NetworkSpeedMonitor.shared.isCardOpen = true
        }
        // Tick the popover every second so countdowns update live while open.
        // Added in .common mode so it keeps firing during UI tracking.
        popoverTickTimer?.invalidate()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.viewModel.tick()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        popoverTickTimer = timer

        if settings.claudeEnabled, livePolicy.delay() == 0 {
            refreshClaude()
        }
    }

    private func popoverDidClose() {
        if settings.networkIconStyle == .inline {
            NetworkSpeedMonitor.shared.isCardOpen = false
        }
        popoverTickTimer?.invalidate()
        popoverTickTimer = nil
        UpdateController.shared.clearUpdatedMessage()
    }

    // MARK: - Settings window

    private func openSettings() {
        LogService.shared.log(.debug, .ui, "Settings window opened")
        popover?.close()

        if settingsWindow == nil {
            let hosting = NSHostingController(rootView: SettingsView(settings: settings, viewModel: viewModel))
            let window = NSWindow(contentViewController: hosting)
            window.title = "Burnrate Settings"
            window.styleMask = [.titled, .closable, .resizable, .miniaturizable]
            window.minSize = NSSize(width: 720, height: 520)
            window.setContentSize(NSSize(width: 760, height: 610))
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }

        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
        settingsWindow?.orderFrontRegardless()
    }

    // MARK: - Polling

    private func poll() {
        guard !isRefreshing else {
            LogService.shared.log(.debug, .polling, "Refresh already in progress — ignoring duplicate poll() call")
            return
        }
        // The notification-based flag alone is not enough: when the system
        // goes straight into full sleep (lid close, idle sleep) the
        // screensDidSleep notification is never delivered to this process,
        // so also ask the window server directly whether the main display
        // is currently dark.
        guard !isDisplayAsleep, CGDisplayIsAsleep(CGMainDisplayID()) == 0 else {
            // Almost certainly a dark wake: the CPU briefly woke to run
            // timers like this one but the screen never turned back on. A
            // live Keychain read would fail here anyway (macOS blocks it
            // with "no UI possible"), so skip the fetch rather than burn a
            // request on a call likely to fail. didWakeFromSleep() will
            // trigger an immediate poll once a real wake happens.
            LogService.shared.log(.debug, .polling, "Skipping poll — display is asleep")
            didSkipPollWhileAsleep = true
            scheduleNext(after: normalInterval)
            return
        }
        didSkipPollWhileAsleep = false
        isRefreshing = true
        Task { @MainActor in
            defer { isRefreshing = false }
            if settings.claudeEnabled { livePolicy.fetchStarted() }
            let claudeTask = settings.claudeEnabled
                ? Task { @MainActor in await viewModel.refresh() }
                : nil
            let codexTask = settings.codexEnabled
                ? Task { @MainActor in await viewModel.refreshCodex() }
                : nil
            let glmTask = settings.glmEnabled
                ? Task { @MainActor in await viewModel.refreshGLM() }
                : nil

            let outcome = await claudeTask?.value ?? .success
            let codexSucceeded = await codexTask?.value ?? false
            let glmSucceeded = await glmTask?.value ?? false
            scheduleNext(after: backOffDelay(after: outcome) ?? normalInterval)
            if outcome == .success || codexSucceeded || glmSucceeded {
                scheduleResetTimer()
            }
        }
    }

    /// How long to wait after a 429, nil for any other outcome.
    private func backOffDelay(after outcome: RefreshOutcome) -> TimeInterval? {
        guard case .rateLimited(let retryAfter) = outcome else { return nil }
        let delay = min(max(retryAfter ?? backoffInterval, backoffInterval), maxBackoffInterval)
        livePolicy.wasRateLimited(until: Date().addingTimeInterval(delay), slowest: normalInterval)
        LogService.shared.log(.warning, .polling, "Backing off to \(Int(delay / 60)) minutes after 429")
        return delay
    }

    // MARK: - Live Claude usage

    private func startFollowingClaudeCode() {
        let monitor = ClaudeActivityMonitor { [weak self] in
            self?.claudeCodeDidWork()
        }
        monitor.start()
        activityMonitor = monitor
    }

    /// Fetches now, or as soon as the policy allows. The delayed fetch also
    /// picks up the last reply after Claude Code goes quiet.
    private func claudeCodeDidWork() {
        // Switched off in Settings.
        guard settings.claudeEnabled, settings.claudeLiveUsage else { return }
        // A fetch is already on its way.
        guard liveTimer == nil else { return }

        let timer = Timer(timeInterval: livePolicy.delay(), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.liveTimer = nil
                self?.refreshClaude()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        liveTimer = timer
    }

    /// Fetches only Claude, leaving the regular poll's schedule alone.
    private func refreshClaude() {
        guard !isRefreshing else {
            LogService.shared.log(.debug, .polling, "Refresh already in progress, so the live one is skipped")
            return
        }
        guard !isDisplayAsleep, CGDisplayIsAsleep(CGMainDisplayID()) == 0 else {
            LogService.shared.log(.debug, .polling, "Skipping live refresh, the display is asleep")
            didSkipPollWhileAsleep = true
            return
        }
        isRefreshing = true
        livePolicy.fetchStarted()
        Task { @MainActor in
            defer { isRefreshing = false }
            let outcome = await viewModel.refresh(includesTokens: false)
            if let delay = backOffDelay(after: outcome) {
                scheduleNext(after: delay)
            }
            if outcome == .success {
                scheduleResetTimer()
            }
        }
    }

    /// Fetches an AI as soon as it is switched on, instead of leaving it empty
    /// until the next poll.
    private func refreshNewlyTrackedProviders() {
        let current = settings.trackedProviders
        let added = current.subtracting(trackedProviders)
        trackedProviders = current

        for provider in added {
            LogService.shared.log(.info, .polling, "\(provider.title) is now tracked, fetching its usage")
            Task { @MainActor in
                await refresh(provider)
                scheduleResetTimer()
            }
        }
    }

    private func refresh(_ provider: MenuBarProvider) async {
        switch provider {
        case .claude: _ = await viewModel.refresh()
        case .codex: _ = await viewModel.refreshCodex()
        case .glm: _ = await viewModel.refreshGLM()
        }
    }

    /// Fires a one-shot timer exactly when the soonest period resets,
    /// so the data refreshes right at the boundary instead of waiting
    /// for the next regular poll interval.
    private func scheduleResetTimer() {
        resetTimer?.invalidate()
        resetTimer = nil

        let claudeDates = settings.claudeEnabled
            ? [viewModel.session?.resetsAt, viewModel.weekly?.resetsAt].compactMap { $0 }
            : []
        let codexDates = settings.codexEnabled
            ? viewModel.codexLimits.compactMap(\.period.resetsAt)
            : []
        let glmDates = settings.glmEnabled
            ? viewModel.glmLimits.compactMap(\.period.resetsAt)
            : []
        let dates = claudeDates + codexDates + glmDates
        guard let soonest = dates.min(), soonest.timeIntervalSinceNow > 0 else { return }

        LogService.shared.log(.debug, .polling, "Reset timer armed for \(Self.logFormatter.string(from: soonest)) (in \(Int(soonest.timeIntervalSinceNow))s)")
        resetTimer = Timer(fire: soonest, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.poll()
            }
        }
        RunLoop.main.add(resetTimer!, forMode: .common)
    }

    private func scheduleNext(after interval: TimeInterval) {
        let next = Date().addingTimeInterval(interval)
        viewModel.setNextUpdate(next)
        LogService.shared.log(.debug, .polling, "Next poll scheduled for \(Self.logFormatter.string(from: next)) (in \(Int(interval))s)")
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.poll()
            }
        }
    }

    private static let logFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()
}

extension AppDelegate: UNUserNotificationCenterDelegate {
    // Present banners/sound even when Burnrate is the foreground app.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }
}
