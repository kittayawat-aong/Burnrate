import AppKit
import Combine

/// A separate menu bar icon showing the current connection (Wi-Fi or LAN)
/// with a details menu: status, live download/upload speed, local IP and
/// interface. Speed is only sampled while the menu is open.
final class NetworkStatusItemController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let monitor = NetworkMonitorService.shared
    private let onOpenSettings: () -> Void
    private let onQuit: () -> Void

    private let menu = NSMenu()
    private let statusLine = NSMenuItem()
    private let speedLine = NSMenuItem()
    private let addressLine = NSMenuItem()
    private let interfaceLine = NSMenuItem()

    private var cancellable: AnyCancellable?
    private var sampleTimer: Timer?
    private var previousSample: (date: Date, counters: InterfaceCounters)?

    init(onOpenSettings: @escaping () -> Void, onQuit: @escaping () -> Void) {
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.onOpenSettings = onOpenSettings
        self.onQuit = onQuit
        super.init()

        buildMenu()
        statusItem.menu = menu
        refreshIcon()
        refreshDetails()

        cancellable = monitor.objectWillChange.sink { [weak self] in
            DispatchQueue.main.async {
                self?.refreshIcon()
                self?.refreshDetails()
            }
        }
    }

    /// Removes the icon from the menu bar.
    func remove() {
        stopSampling()
        cancellable = nil
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    // MARK: - Menu

    private func buildMenu() {
        menu.autoenablesItems = false
        menu.delegate = self

        for line in [statusLine, speedLine, addressLine, interfaceLine] {
            line.isEnabled = false
            menu.addItem(line)
        }
        menu.addItem(.separator())

        let networkSettings = NSMenuItem(title: "Open Network Settings", action: #selector(openNetworkSettings), keyEquivalent: "")
        networkSettings.target = self
        menu.addItem(networkSettings)

        let burnrateSettings = NSMenuItem(title: "Burnrate Settings", action: #selector(openBurnrateSettings), keyEquivalent: "")
        burnrateSettings.target = self
        menu.addItem(burnrateSettings)

        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Burnrate", action: #selector(quit), keyEquivalent: "")
        quit.target = self
        menu.addItem(quit)
    }

    @objc private func openNetworkSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Network-Settings.extension") else { return }
        NSWorkspace.shared.open(url)
    }

    @objc private func openBurnrateSettings() { onOpenSettings() }
    @objc private func quit() { onQuit() }

    // MARK: - NSMenuDelegate

    func menuWillOpen(_ menu: NSMenu) {
        previousSample = nil
        speedLine.title = "Speed: measuring…"
        refreshDetails()
        sampleSpeed()

        // .common mode keeps the timer firing while the menu is tracking.
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.sampleSpeed()
        }
        RunLoop.main.add(timer, forMode: .common)
        sampleTimer = timer
    }

    func menuDidClose(_ menu: NSMenu) {
        stopSampling()
    }

    private func stopSampling() {
        sampleTimer?.invalidate()
        sampleTimer = nil
        previousSample = nil
    }

    // MARK: - Icon

    private func refreshIcon() {
        guard let button = statusItem.button else { return }
        let connection = monitor.connection

        button.image = connection.menuBarImage(pointSize: 14)
        button.toolTip = connection.description
    }

    // MARK: - Details

    private func refreshDetails() {
        let connection = monitor.connection
        let name = monitor.interfaceName

        statusLine.title = connection == .offline
            ? "Not connected"
            : "\(connection.description): Connected"

        if let name {
            let address = NetworkMonitorService.ipv4Address(of: name) ?? "unavailable"
            addressLine.title = "IP: \(address)"
            interfaceLine.title = "Interface: \(name)"
        } else {
            addressLine.title = "IP: —"
            interfaceLine.title = "Interface: —"
        }

        if connection == .offline || name == nil {
            speedLine.title = "Speed: —"
        }
    }

    private func sampleSpeed() {
        guard let name = monitor.interfaceName,
              let counters = NetworkMonitorService.counters(of: name) else {
            speedLine.title = "Speed: —"
            return
        }

        let now = Date()
        defer { previousSample = (now, counters) }
        guard let previous = previousSample else { return }

        let elapsed = now.timeIntervalSince(previous.date)
        guard elapsed > 0 else { return }

        // Wrapping subtraction handles the 32-bit counters rolling over.
        let downloaded = Double(counters.received &- previous.counters.received)
        let uploaded = Double(counters.sent &- previous.counters.sent)
        let down = Self.formatRate(downloaded / elapsed)
        let up = Self.formatRate(uploaded / elapsed)
        speedLine.title = "Speed: \(down) ↓ | \(up) ↑"
    }

    private static func formatRate(_ bytesPerSecond: Double) -> String {
        let megabyte = 1_048_576.0
        if bytesPerSecond >= megabyte {
            return String(format: "%.1f MB/s", bytesPerSecond / megabyte)
        }
        return String(format: "%.0f KB/s", bytesPerSecond / 1024)
    }
}
