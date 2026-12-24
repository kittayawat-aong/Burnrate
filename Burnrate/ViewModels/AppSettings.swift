import Foundation
import Combine

/// An AI that Burnrate can track. `AppSettings.menuBarProvider` is the one in
/// focus, shown in both the menu bar and the popover.
enum MenuBarProvider: String, CaseIterable, Identifiable {
    case claude
    case codex
    case glm

    var id: String { rawValue }
    var title: String {
        switch self {
        case .claude: return "Claude"
        case .codex: return "Codex"
        case .glm: return "GLM"
        }
    }
}

/// Where the Wi-Fi / LAN indicator appears in the menu bar.
enum NetworkIconStyle: String, CaseIterable, Identifiable {
    case off
    /// Appended after Burnrate's usage text (saves menu bar space).
    case inline
    /// Its own menu bar icon with a details menu.
    case separate

    var id: String { rawValue }
    var title: String {
        switch self {
        case .off: return "Off"
        case .inline: return "Next to usage"
        case .separate: return "Separate icon"
        }
    }
}

/// User preferences for what Burnrate displays. Persisted to UserDefaults and
/// shared across the menu bar, popover, and settings window.
@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    // Providers
    @Published var claudeEnabled: Bool { didSet { defaults.set(claudeEnabled, forKey: Keys.claudeEnabled) } }
    @Published var codexEnabled: Bool { didSet { defaults.set(codexEnabled, forKey: Keys.codexEnabled) } }
    /// Off by default: the key is only discoverable when opencode's
    /// auth.json holds a z.ai coding-plan entry, which most users lack.
    @Published var glmEnabled: Bool { didSet { defaults.set(glmEnabled, forKey: Keys.glmEnabled) } }

    // Menu bar
    @Published var menuBarShowSession: Bool { didSet { defaults.set(menuBarShowSession, forKey: Keys.menuBarShowSession) } }
    @Published var menuBarShowCountdown: Bool { didSet { defaults.set(menuBarShowCountdown, forKey: Keys.menuBarShowCountdown) } }
    @Published var menuBarShowWeekly: Bool { didSet { defaults.set(menuBarShowWeekly, forKey: Keys.menuBarShowWeekly) } }
    /// When on, the menu bar shows only the usage percentage on small screens
    /// (see `AppDelegate.isCompactMenuBar`), dropping countdown and weekly.
    @Published var menuBarAutoCompact: Bool { didSet { defaults.set(menuBarAutoCompact, forKey: Keys.menuBarAutoCompact) } }
    /// Where the Wi-Fi / LAN indicator is shown (or off).
    @Published var networkIconStyle: NetworkIconStyle { didSet { defaults.set(networkIconStyle.rawValue, forKey: Keys.networkIconStyle) } }
    @Published var menuBarProvider: MenuBarProvider {
        didSet { defaults.set(menuBarProvider.rawValue, forKey: Keys.menuBarProvider) }
    }

    // Popover
    @Published var popoverShowAccount: Bool { didSet { defaults.set(popoverShowAccount, forKey: Keys.popoverShowAccount) } }
    @Published var popoverShowWeekly: Bool { didSet { defaults.set(popoverShowWeekly, forKey: Keys.popoverShowWeekly) } }
    @Published var popoverShowTokens: Bool { didSet { defaults.set(popoverShowTokens, forKey: Keys.popoverShowTokens) } }

    // Notifications
    /// When Claude Code's token expires, run the CLI once to renew it.
    @Published var claudeAutoRenewToken: Bool { didSet { defaults.set(claudeAutoRenewToken, forKey: Keys.claudeAutoRenewToken) } }
    /// Fetch Claude usage while Claude Code is working, not only on the interval.
    @Published var claudeLiveUsage: Bool { didSet { defaults.set(claudeLiveUsage, forKey: Keys.claudeLiveUsage) } }
    @Published var notifyEnabled: Bool { didSet { defaults.set(notifyEnabled, forKey: Keys.notifyEnabled) } }
    /// Warn when usage is on course to run out before the window resets.
    @Published var notifyRunOutEarly: Bool { didSet { defaults.set(notifyRunOutEarly, forKey: Keys.notifyRunOutEarly) } }
    @Published var notifyOnReset: Bool { didSet { defaults.set(notifyOnReset, forKey: Keys.notifyOnReset) } }
    @Published var notifyThreshold: Double { didSet { defaults.set(notifyThreshold, forKey: Keys.notifyThreshold) } }

    // Polling
    @Published var pollIntervalMinutes: Int { didSet { defaults.set(pollIntervalMinutes, forKey: Keys.pollIntervalMinutes) } }

    // Updates
    @Published var updateCheckAutomatically: Bool { didSet { defaults.set(updateCheckAutomatically, forKey: Keys.updateCheckAutomatically) } }

    // Time format
    @Published var use24HourClock: Bool { didSet { defaults.set(use24HourClock, forKey: Keys.use24HourClock) } }

    // Keep awake
    @Published var caffeinateMode: CaffeinateMode {
        didSet {
            defaults.set(caffeinateMode.rawValue, forKey: Keys.caffeinateMode)
            CaffeinateService.shared.updateMode(caffeinateMode)
        }
    }

    // Debug / simulation (throwaway play feature — does not touch real quota)
    @Published var debugSimulate: Bool { didSet { defaults.set(debugSimulate, forKey: Keys.debugSimulate) } }
    @Published var debugSessionPercent: Double { didSet { defaults.set(debugSessionPercent, forKey: Keys.debugSessionPercent) } }
    @Published var debugWeeklyPercent: Double { didSet { defaults.set(debugWeeklyPercent, forKey: Keys.debugWeeklyPercent) } }

    private init() {
        let store = UserDefaults.standard
        func bool(_ key: String, default fallback: Bool) -> Bool {
            store.object(forKey: key) == nil ? fallback : store.bool(forKey: key)
        }
        func double(_ key: String, default fallback: Double) -> Double {
            store.object(forKey: key) == nil ? fallback : store.double(forKey: key)
        }
        func int(_ key: String, default fallback: Int) -> Int {
            store.object(forKey: key) == nil ? fallback : store.integer(forKey: key)
        }
        // didSet does not fire during init, so these are pure loads.
        claudeEnabled = bool(Keys.claudeEnabled, default: true)
        codexEnabled = bool(Keys.codexEnabled, default: true)
        glmEnabled = bool(Keys.glmEnabled, default: false)
        menuBarShowSession = bool(Keys.menuBarShowSession, default: true)
        menuBarShowCountdown = bool(Keys.menuBarShowCountdown, default: true)
        menuBarShowWeekly = bool(Keys.menuBarShowWeekly, default: false)
        menuBarAutoCompact = bool(Keys.menuBarAutoCompact, default: true)
        networkIconStyle = NetworkIconStyle(rawValue: store.string(forKey: Keys.networkIconStyle) ?? "") ?? .inline
        menuBarProvider = MenuBarProvider(
            rawValue: store.string(forKey: Keys.menuBarProvider) ?? ""
        ) ?? .claude
        popoverShowAccount = bool(Keys.popoverShowAccount, default: true)
        popoverShowWeekly = bool(Keys.popoverShowWeekly, default: true)
        popoverShowTokens = bool(Keys.popoverShowTokens, default: true)
        claudeAutoRenewToken = bool(Keys.claudeAutoRenewToken, default: true)
        claudeLiveUsage = bool(Keys.claudeLiveUsage, default: true)
        updateCheckAutomatically = bool(Keys.updateCheckAutomatically, default: true)
        notifyEnabled = bool(Keys.notifyEnabled, default: true)
        notifyRunOutEarly = bool(Keys.notifyRunOutEarly, default: true)
        notifyOnReset = bool(Keys.notifyOnReset, default: true)
        notifyThreshold = double(Keys.notifyThreshold, default: 80)
        pollIntervalMinutes = int(Keys.pollIntervalMinutes, default: 5)
        use24HourClock = bool(Keys.use24HourClock, default: false)
        caffeinateMode = CaffeinateMode(
            rawValue: store.string(forKey: Keys.caffeinateMode) ?? ""
        ) ?? .system
        debugSimulate = bool(Keys.debugSimulate, default: false)
        debugSessionPercent = double(Keys.debugSessionPercent, default: 40)
        debugWeeklyPercent = double(Keys.debugWeeklyPercent, default: 15)
        trackFocusedProvider()
        Self.removeRetiredKeys(from: store)
    }

    // MARK: - Tracked AIs

    var trackedProviders: Set<MenuBarProvider> {
        Set(MenuBarProvider.allCases.filter { isTracking($0) })
    }

    func isTracking(_ provider: MenuBarProvider) -> Bool {
        switch provider {
        case .claude: return claudeEnabled
        case .codex: return codexEnabled
        case .glm: return glmEnabled
        }
    }

    /// The AI in focus always stays tracked, so turning it off is refused.
    func setTracking(_ isOn: Bool, for provider: MenuBarProvider) {
        guard isOn || provider != menuBarProvider else {
            LogService.shared.log(.warning, .settings, "\(provider.title) is shown in the menu bar, so it stays tracked")
            return
        }
        switch provider {
        case .claude: claudeEnabled = isOn
        case .codex: codexEnabled = isOn
        case .glm: glmEnabled = isOn
        }
    }

    /// Shows `provider` in the menu bar and popover, tracking it if needed.
    func focus(on provider: MenuBarProvider) {
        setTracking(true, for: provider)
        menuBarProvider = provider
    }

    /// Before build 49 the menu bar could point at an AI that was switched
    /// off. Move the focus to one that is tracked, or track the chosen one.
    private func trackFocusedProvider() {
        guard !isTracking(menuBarProvider) else { return }
        let firstTracked = MenuBarProvider.allCases.first { isTracking($0) }
        focus(on: firstTracked ?? menuBarProvider)
    }

    /// Webhook and MQTT were removed in build 48. Their saved values included
    /// a plain-text broker password, so they are deleted rather than left behind.
    private static func removeRetiredKeys(from store: UserDefaults) {
        let retiredKeys = [
            "webhookEnabled", "webhookURL",
            "mqttEnabled", "mqttHost", "mqttUsername", "mqttTopic", "mqttPassword",
            "mqttPersistentMigrationComplete"
        ]
        for key in retiredKeys {
            store.removeObject(forKey: key)
        }
    }

    private enum Keys {
        static let claudeEnabled = "claudeEnabled"
        static let codexEnabled = "codexEnabled"
        static let glmEnabled = "glmEnabled"
        static let menuBarShowSession = "menuBarShowSession"
        static let menuBarShowCountdown = "menuBarShowCountdown"
        static let menuBarShowWeekly = "menuBarShowWeekly"
        static let menuBarProvider = "menuBarProvider"
        static let networkIconStyle = "networkIconStyle"
        static let menuBarAutoCompact = "menuBarAutoCompact"
        static let popoverShowAccount = "popoverShowAccount"
        static let popoverShowWeekly = "popoverShowWeekly"
        static let popoverShowTokens = "popoverShowTokens"
        static let claudeAutoRenewToken = "claudeAutoRenewToken"
        static let claudeLiveUsage = "claudeLiveUsage"
        static let updateCheckAutomatically = "updateCheckAutomatically"
        static let notifyEnabled = "notifyEnabled"
        static let notifyRunOutEarly = "notifyRunOutEarly"
        static let notifyOnReset = "notifyOnReset"
        static let notifyThreshold = "notifyThreshold"
        static let pollIntervalMinutes = "pollIntervalMinutes"
        static let use24HourClock = "use24HourClock"
        static let caffeinateMode = "caffeinateMode"
        static let debugSimulate = "debugSimulate"
        static let debugSessionPercent = "debugSessionPercent"
        static let debugWeeklyPercent = "debugWeeklyPercent"
    }
}

/// App version info from the bundle, e.g. "1.0 (1)".
enum AppInfo {
    static var version: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }
}
