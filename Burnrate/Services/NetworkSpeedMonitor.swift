import Foundation
import Combine

/// Samples the active interface's byte counters once a second for as long as
/// a network icon is shown, and keeps the last minute, so the card has a
/// full graph the moment it opens.
final class NetworkSpeedMonitor: ObservableObject {
    static let shared = NetworkSpeedMonitor(network: .shared)

    struct Sample: Identifiable {
        let id: Int
        let date: Date
        let downloadRate: Double
        let uploadRate: Double
    }

    static let historyLength = 60
    /// A longer pause means the Mac slept, so the old samples no longer
    /// belong on a graph of the last minute.
    private static let longestGap: TimeInterval = 5

    // Not @Published: redrawing a closed card every second costs far more than
    // the sampling itself, so views are only told while the card is open.
    private(set) var samples: [Sample] = []
    private(set) var ipAddress: String?

    /// Set while the network card, or the popover that includes it, is open.
    var isCardOpen = false {
        didSet {
            if isCardOpen { objectWillChange.send() }
        }
    }

    private let network: NetworkMonitorService
    private var timer: Timer?
    private var previous: (date: Date, interface: String, counters: InterfaceCounters)?
    private var nextID = 0

    init(network: NetworkMonitorService) {
        self.network = network
    }

    func start() {
        // Already sampling; restarting would throw away the graph.
        guard timer == nil else { return }
        samples = []
        takeSample()

        // .common mode keeps the timer firing during UI tracking.
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.takeSample()
                self?.notifyOpenCard()
            }
        }
        // Lets macOS group the wake-ups to save power.
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        previous = nil
    }

    private func notifyOpenCard() {
        // Closed is the usual state; the card catches up when it opens.
        guard isCardOpen else { return }
        objectWillChange.send()
    }

    private func takeSample() {
        // No interface is the normal offline state, so there is nothing to log.
        guard let name = network.interfaceName,
              let counters = NetworkMonitorService.counters(of: name) else {
            samples = []
            ipAddress = nil
            previous = nil
            return
        }
        ipAddress = NetworkMonitorService.ipv4Address(of: name)

        let now = Date()
        defer { previous = (now, name, counters) }

        // The first reading only sets the baseline. After switching interface
        // the old counters don't apply, so start over.
        guard let previous else { return }
        guard previous.interface == name else {
            samples = []
            return
        }
        let elapsed = now.timeIntervalSince(previous.date)
        guard elapsed > 0 else { return }
        guard elapsed < Self.longestGap else {
            samples = []
            return
        }

        // Wrapping subtraction handles the 32-bit counters rolling over.
        let downloaded = Double(counters.received &- previous.counters.received)
        let uploaded = Double(counters.sent &- previous.counters.sent)
        append(downloadRate: downloaded / elapsed, uploadRate: uploaded / elapsed, at: now)
    }

    private func append(downloadRate: Double, uploadRate: Double, at date: Date) {
        samples.append(Sample(id: nextID, date: date, downloadRate: downloadRate, uploadRate: uploadRate))
        nextID += 1
        if samples.count > Self.historyLength {
            samples.removeFirst(samples.count - Self.historyLength)
        }
    }
}
