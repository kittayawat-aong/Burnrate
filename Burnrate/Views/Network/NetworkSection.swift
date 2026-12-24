import SwiftUI

/// Short version of the network card, shown inside the usage popover when the
/// network icon sits next to the usage and has no card of its own.
struct NetworkSection: View {
    @ObservedObject var network: NetworkMonitorService
    @ObservedObject var speed: NetworkSpeedMonitor

    private var isConnected: Bool { network.connection != .offline }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Image(network.connection.assetName)
                    .resizable()
                    .frame(width: 16, height: 16)
                    .foregroundStyle(isConnected ? Theme.text : Theme.alarm)
                    .accessibilityHidden(true)
                Text(network.connection.description)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                Spacer(minLength: 8)
                if isConnected { rates }
            }
            if isConnected {
                SpeedGraph(samples: speed.samples)
                    .frame(height: 40)
                    .help("Last 60 seconds")
                address
            }
        }
    }

    private var rates: some View {
        HStack(spacing: 10) {
            rate(icon: .download, color: Theme.live, label: "Download", value: speed.samples.last?.downloadRate)
            rate(icon: .upload, color: Theme.secondaryText, label: "Upload", value: speed.samples.last?.uploadRate)
        }
        .font(.system(size: 12))
    }

    private func rate(icon: ThemeIcon, color: Color, label: String, value: Double?) -> some View {
        let formatted = value.map { DataRate($0) }
        let text = formatted.map { "\($0.number) \($0.unit)" } ?? "–"
        return HStack(spacing: 3) {
            icon.view(size: 12).foregroundStyle(color)
            Text(text).monospacedDigit()
        }
        .fixedSize()
        .help(label)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(text)")
    }

    private var address: some View {
        HStack(spacing: 8) {
            LabeledLine(label: "IP address", value: speed.ipAddress ?? "Unavailable")
            if let address = speed.ipAddress {
                CopyButton(value: address, label: "Copy IP address")
            }
        }
        .font(.system(size: 12))
        .help("Interface \(network.interfaceName ?? "unknown")")
    }
}
