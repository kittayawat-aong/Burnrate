import Foundation
import Combine
import Network
import Darwin
import AppKit

/// How the Mac is currently connected, for the menu bar indicator.
enum NetworkConnection {
    case wifi
    case ethernet
    /// Connected through something else (cellular tether, VPN-only, ...).
    case other
    case offline

    /// SF Symbol shown in the menu bar.
    var symbolName: String {
        switch self {
        case .wifi: return "wifi"
        case .ethernet: return "chevron.left.chevron.right" // unused: see menuBarImage
        case .other: return "network"
        case .offline: return "wifi.slash"
        }
    }

    var description: String {
        switch self {
        case .wifi: return "Wi-Fi"
        case .ethernet: return "Ethernet (LAN)"
        case .other: return "Other network"
        case .offline: return "No network"
        }
    }
}

extension NetworkConnection {
    /// Template image for the menu bar. Wired connections use the bundled
    /// Lucide `ethernet-port` icon; the rest use SF Symbols.
    func menuBarImage(pointSize: CGFloat) -> NSImage? {
        let image: NSImage?
        if self == .ethernet {
            image = NSImage(named: "EthernetPort")
            image?.size = NSSize(width: pointSize + 2, height: pointSize + 2)
        } else {
            let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .regular)
            image = NSImage(systemSymbolName: symbolName, accessibilityDescription: description)?
                .withSymbolConfiguration(config)
        }
        image?.isTemplate = true
        image?.accessibilityDescription = description
        return image
    }
}

/// Cumulative bytes received/sent on an interface since boot.
struct InterfaceCounters {
    // `if_data` reports 32-bit counters that wrap; keep them 32-bit and use
    // wrapping subtraction when computing a rate.
    let received: UInt32
    let sent: UInt32
}

/// Watches the system's primary network path with `NWPathMonitor` and
/// publishes whether it is Wi-Fi or wired Ethernet, plus the interface used.
/// It only observes local routing state; it makes no network requests.
final class NetworkMonitorService: ObservableObject {
    static let shared = NetworkMonitorService()

    @Published private(set) var connection: NetworkConnection = .offline
    /// BSD name of the preferred Wi-Fi/Ethernet interface (e.g. "en0").
    @Published private(set) var interfaceName: String?

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "dev.raywel.Burnrate.network-monitor")

    private init() {}

    func start() {
        // The handler runs on `queue`, so it must not touch MainActor state
        // directly; hop to the main actor to publish.
        monitor.pathUpdateHandler = { [weak self] path in
            let (connection, interfaceName) = Self.classify(path)
            Task { @MainActor in
                self?.update(to: connection, interfaceName: interfaceName)
            }
        }
        monitor.start(queue: queue)
    }

    func stop() {
        monitor.cancel()
    }

    private func update(to newConnection: NetworkConnection, interfaceName newName: String?) {
        guard newConnection != connection || newName != interfaceName else { return }
        connection = newConnection
        interfaceName = newName
        LogService.shared.log(.info, .ui, "Network changed — \(newConnection.description) (\(newName ?? "no interface"))")
    }

    /// `availableInterfaces` is ordered by the system's routing preference,
    /// so the first Wi-Fi or Ethernet entry is the one traffic prefers.
    nonisolated private static func classify(_ path: NWPath) -> (NetworkConnection, String?) {
        guard path.status == .satisfied else { return (.offline, nil) }

        for interface in path.availableInterfaces {
            switch interface.type {
            case .wifi: return (.wifi, interface.name)
            case .wiredEthernet: return (.ethernet, interface.name)
            default: continue
            }
        }
        return (.other, path.availableInterfaces.first?.name)
    }

    // MARK: - Interface details (read from the OS, no network access)

    /// First IPv4 address assigned to `interfaceName`, if any.
    nonisolated static func ipv4Address(of interfaceName: String) -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return nil }
        defer { freeifaddrs(list) }

        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let entry = pointer.pointee
            guard String(cString: entry.ifa_name) == interfaceName,
                  let address = entry.ifa_addr,
                  address.pointee.sa_family == UInt8(AF_INET) else { continue }

            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let result = getnameinfo(address, socklen_t(address.pointee.sa_len),
                                     &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
            if result == 0 { return String(cString: host) }
        }
        return nil
    }

    /// Cumulative byte counters for `interfaceName`, if the interface exists.
    nonisolated static func counters(of interfaceName: String) -> InterfaceCounters? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return nil }
        defer { freeifaddrs(list) }

        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let entry = pointer.pointee
            guard String(cString: entry.ifa_name) == interfaceName,
                  let address = entry.ifa_addr,
                  address.pointee.sa_family == UInt8(AF_LINK),
                  let data = entry.ifa_data else { continue }

            let stats = data.assumingMemoryBound(to: if_data.self).pointee
            return InterfaceCounters(received: stats.ifi_ibytes, sent: stats.ifi_obytes)
        }
        return nil
    }
}
