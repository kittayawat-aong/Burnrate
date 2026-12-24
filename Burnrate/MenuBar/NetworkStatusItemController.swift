import AppKit
import Combine

/// A separate menu bar icon showing the current connection (Wi-Fi or LAN).
/// Clicking it opens the network card. Speed is sampled the whole time the
/// icon is shown, so the card's graph is ready when it opens.
final class NetworkStatusItemController: NSObject {
    private let statusItem: NSStatusItem
    private let network = NetworkMonitorService.shared
    private let speed: NetworkSpeedMonitor
    private let onOpenSettings: () -> Void
    private let onQuit: () -> Void
    private var presenter: PopoverPresenter?
    private var cancellable: AnyCancellable?

    init(onOpenSettings: @escaping () -> Void, onQuit: @escaping () -> Void) {
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.speed = NetworkSpeedMonitor(network: network)
        self.onOpenSettings = onOpenSettings
        self.onQuit = onQuit
        super.init()

        statusItem.button?.target = self
        statusItem.button?.action = #selector(toggleCard)
        presenter = makePresenter()
        refreshIcon()
        speed.start()

        cancellable = network.objectWillChange.sink { [weak self] in
            DispatchQueue.main.async { self?.refreshIcon() }
        }
    }

    /// Removes the icon from the menu bar.
    func remove() {
        presenter?.close()
        speed.stop()
        cancellable = nil
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    private func makePresenter() -> PopoverPresenter {
        let card = NetworkCard(
            network: network,
            speed: speed,
            onOpenNetworkSettings: { [weak self] in self?.openNetworkSettings() },
            onOpenSettings: { [weak self] in self?.openBurnrateSettings() },
            onQuit: onQuit
        )
        return PopoverPresenter(
            content: card,
            onOpen: { [weak self] in self?.speed.isCardOpen = true },
            onClose: { [weak self] in self?.speed.isCardOpen = false }
        )
    }

    @objc private func toggleCard() {
        guard let button = statusItem.button else { return }
        presenter?.toggle(from: button)
    }

    private func openBurnrateSettings() {
        presenter?.close()
        onOpenSettings()
    }

    private func openNetworkSettings() {
        presenter?.close()
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Network-Settings.extension") else {
            LogService.shared.log(.error, .ui, "Network Settings link is not a valid URL")
            return
        }
        NSWorkspace.shared.open(url)
    }

    private func refreshIcon() {
        guard let button = statusItem.button else { return }
        button.image = network.connection.menuBarImage(size: 18)
        button.toolTip = network.connection.description
    }
}
