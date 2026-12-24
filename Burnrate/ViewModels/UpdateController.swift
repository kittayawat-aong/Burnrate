import AppKit
import Combine

/// Checks for new versions once a day and carries out the update.
final class UpdateController: ObservableObject {
    static let shared = UpdateController()

    enum State {
        case idle
        case checking
        case upToDate
        case available(AppRelease)
        case installing(AppRelease)
        case installFailed(AppRelease, message: String)
        /// Shown once, right after an update.
        case updated(AppVersion)
    }

    @Published private(set) var state: State = .idle
    /// Why the last check failed. Only shown where the user asked for a check.
    @Published private(set) var checkError: String?

    let method = UpdateService.method()

    private var timer: Timer?
    private var lastCheck: Date?
    private let defaults = UserDefaults.standard

    private static let checkInterval: TimeInterval = 24 * 60 * 60
    private static let updatingFromKey = "updatingFromVersion"

    private init() {}

    func start() {
        reportFinishedUpdate()
        checkIfDue()

        // Checked hourly rather than with one 24-hour timer, which would
        // drift by however long the Mac sleeps.
        let timer = Timer(timeInterval: 60 * 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.checkIfDue()
            }
        }
        timer.tolerance = 5 * 60
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    // MARK: - Check

    private func checkIfDue() {
        // Switched off in Settings.
        guard AppSettings.shared.updateCheckAutomatically else { return }
        // Checked within the last day.
        if let lastCheck, Date().timeIntervalSince(lastCheck) < Self.checkInterval { return }
        Task { await check() }
    }

    func check() async {
        switch state {
        case .checking, .installing:
            LogService.shared.log(.debug, .update, "Already checking or installing, so this check is skipped")
            return
        case .idle, .upToDate, .available, .installFailed, .updated:
            break
        }

        let previous = state
        state = .checking
        checkError = nil
        do {
            let latest = try await UpdateService.fetchLatest()
            lastCheck = Date()
            state = Self.state(after: previous, latest: latest, current: AppVersion.current)
            LogService.shared.log(.info, .update, "Latest version is \(latest.version), this is \(AppInfo.version)")
        } catch {
            state = previous
            checkError = error.localizedDescription
            LogService.shared.log(.warning, .update, "Update check failed: \(error.localizedDescription)")
        }
    }

    static func state(after previous: State, latest: AppRelease, current: AppVersion?) -> State {
        if let current, latest.version > current { return .available(latest) }
        // Keep the "updated" message until the popover has shown it.
        if case .updated = previous { return previous }
        return .upToDate
    }

    // MARK: - Install

    func install(_ release: AppRelease) {
        guard method == .inApp else {
            NSWorkspace.shared.open(release.page)
            return
        }
        LogService.shared.log(.info, .update, "Updating to \(release.version)")
        state = .installing(release)
        defaults.set(AppVersion.current?.description, forKey: Self.updatingFromKey)

        Task {
            do {
                // On success the installer quits this app before returning.
                try await UpdateService.install()
                state = .upToDate
            } catch {
                state = .installFailed(release, message: error.localizedDescription)
            }
            defaults.removeObject(forKey: Self.updatingFromKey)
        }
    }

    /// After an update the new version finds the note its predecessor left.
    private func reportFinishedUpdate() {
        guard let text = defaults.string(forKey: Self.updatingFromKey) else { return }
        defaults.removeObject(forKey: Self.updatingFromKey)
        guard let previous = AppVersion(text), let current = AppVersion.current, current > previous else {
            LogService.shared.log(.warning, .update, "The update from \(text) did not finish")
            return
        }
        LogService.shared.log(.info, .update, "Updated from \(previous) to \(current)")
        state = .updated(current)
    }

    /// Called when the popover closes, so "Updated" is only shown once.
    func clearUpdatedMessage() {
        if case .updated = state { state = .upToDate }
    }
}
