import AppKit
import SwiftUI

/// Details for the current connection: live speed, a one-minute graph, and
/// the local IP address.
struct NetworkCard: View {
    @ObservedObject var network: NetworkMonitorService
    @ObservedObject var speed: NetworkSpeedMonitor

    var onOpenNetworkSettings: () -> Void
    var onOpenSettings: () -> Void
    var onQuit: () -> Void

    @State private var didCopy = false

    private var isConnected: Bool { network.connection != .offline }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if isConnected {
                speeds
                graph
                details
            }
            footer
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .frame(width: 336)
        .foregroundStyle(Theme.text)
        .background(Theme.surface)
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 12) {
            Image(network.connection.assetName)
                .resizable()
                .frame(width: 24, height: 24)
                .foregroundStyle(isConnected ? Theme.text : Theme.alarm)
                .frame(width: 40, height: 40)
                .background(Theme.control, in: RoundedRectangle(cornerRadius: 11))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(network.connection.description)
                    .font(.system(size: 15, weight: .semibold))
                statusLine
            }
        }
    }

    private var statusLine: some View {
        HStack(spacing: 6) {
            if isConnected {
                Circle().fill(Theme.live).frame(width: 7, height: 7)
                Text("Connected")
            } else {
                Text("No Wi-Fi or LAN found")
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(Theme.secondaryText)
    }

    // MARK: - Speed

    private var speeds: some View {
        HStack(spacing: 12) {
            rate(icon: .download, color: Theme.live, label: "Download", value: speed.samples.last?.downloadRate)
            rate(icon: .upload, color: Theme.secondaryText, label: "Upload", value: speed.samples.last?.uploadRate)
        }
    }

    private func rate(icon: ThemeIcon, color: Color, label: String, value: Double?) -> some View {
        let formatted = value.map { DataRate($0) }
        return VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 5) {
                icon.view(size: 13).foregroundStyle(color)
                Text(label).foregroundStyle(Theme.secondaryText)
            }
            .font(.system(size: 12))
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(formatted?.number ?? "–")
                    .font(.system(size: 24, weight: .semibold))
                    .tracking(-0.5)
                    .monospacedDigit()
                Text(formatted?.unit ?? "")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var graph: some View {
        VStack(alignment: .leading, spacing: 5) {
            SpeedGraph(samples: speed.samples)
                .frame(height: 56)
            Text("Last 60 seconds")
                .font(.system(size: 11))
                .foregroundStyle(Theme.secondaryText)
        }
    }

    // MARK: - Details

    private var details: some View {
        VStack(spacing: 8) {
            Theme.line.frame(height: 1)
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    LabeledLine(label: "IP address", value: speed.ipAddress ?? "Unavailable")
                    if let address = speed.ipAddress {
                        copyButton(address)
                    }
                }
                .frame(minHeight: 28)
                LabeledLine(label: "Interface", value: network.interfaceName ?? "Unknown")
                    .frame(minHeight: 28)
            }
            .font(.system(size: 13))
        }
    }

    private func copyButton(_ address: String) -> some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(address, forType: .string)
            didCopy = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { didCopy = false }
        } label: {
            (didCopy ? ThemeIcon.check : ThemeIcon.copy).view(size: 15)
                .foregroundStyle(didCopy ? Theme.live : Theme.secondaryText)
                .frame(width: 26, height: 26)
                .background(Theme.control, in: RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .help(didCopy ? "Copied" : "Copy IP address")
        .accessibilityLabel(didCopy ? "Copied" : "Copy IP address")
    }

    // MARK: - Footer

    private var footer: some View {
        VStack(spacing: 10) {
            Theme.line.frame(height: 1)
            HStack(spacing: 2) {
                Button(action: onOpenNetworkSettings) {
                    Text("Network Settings")
                        .font(.system(size: 13, weight: .medium))
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(Theme.control, in: RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)
                Spacer(minLength: 0)
                IconButton(icon: .settings, label: "Burnrate Settings", action: onOpenSettings)
                IconButton(icon: .power, label: "Quit Burnrate", action: onQuit)
            }
        }
    }
}

/// A transfer rate split into number and unit so they can be styled apart.
struct DataRate {
    let number: String
    let unit: String

    init(_ bytesPerSecond: Double) {
        let megabyte = 1_048_576.0
        if bytesPerSecond >= megabyte {
            number = String(format: "%.1f", bytesPerSecond / megabyte)
            unit = "MB/s"
        } else {
            number = String(format: "%.0f", bytesPerSecond / 1024)
            unit = "KB/s"
        }
    }
}
