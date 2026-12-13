import SwiftUI
import UmbraKit

/// The band page: 3D band, battery, connection, name and last sync, then Status and Advanced tabs.
struct BandView: View {
    @Environment(AppModel.self) private var model
    @State private var tab: Tab = .status
    @State private var isRenaming = false
    @State private var draftName = ""

    enum Tab: String, CaseIterable {
        case status = "Status"
        case advanced = "Advanced"
    }

    var body: some View {
        let status = model.band.status
        let battery = BatteryIndicator(percent: status.batteryPercent, isCharging: status.isCharging)
        let isConnected = status.connection == .connected

        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                // Band art on the left; battery and model on the right.
                HStack(alignment: .center, spacing: 12) {
                    Image("BandArt")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 190, height: 190)
                        .accessibilityHidden(true)
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 8) {
                        HStack(alignment: .center, spacing: 14) {
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(battery.label)
                                    .font(.umbraNumber(40))
                                    .foregroundStyle(Theme.paper)
                                if battery.isCharging {
                                    Label("Charging", systemImage: "bolt.fill")
                                        .font(.caption)
                                        .foregroundStyle(Theme.amber)
                                }
                            }
                            BatteryBar(indicator: battery)
                        }
                        Text("WHOOP 5.0")
                            .font(.system(size: 12, weight: .semibold))
                            .tracking(1.6)
                            .foregroundStyle(Theme.mist)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("bandHeader")

                // Connection + name on the left, last sync on the right.
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(isConnected ? Theme.jade : Theme.crimson)
                                .frame(width: 7, height: 7)
                            Text(isConnected ? "CONNECTED" : connectionWord(status.connection))
                                .font(.umbraLabel)
                                .tracking(1.6)
                                .foregroundStyle(isConnected ? Theme.jade : Theme.crimson)
                        }
                        Button {
                            draftName = model.settings.bandName
                            isRenaming = true
                        } label: {
                            HStack(spacing: 8) {
                                Text(model.settings.bandName)
                                    .font(.system(size: 24, weight: .semibold, design: .serif))
                                    .foregroundStyle(Theme.paper)
                                    .lineLimit(1)
                                Image(systemName: "pencil")
                                    .font(.system(size: 13))
                                    .foregroundStyle(Theme.mist)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("bandName")
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 6) {
                        Text("LAST SYNCED").umbraLabelStyle()
                        Text(model.lastSyncedLabel)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Theme.paper)
                    }
                }

                TabSwitcher(selection: $tab)

                switch tab {
                case .status: StatusTab()
                case .advanced: AdvancedTab()
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .background(Theme.ink.ignoresSafeArea())
        .navigationTitle("Band")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.ink, for: .navigationBar)
        .toolbar(.visible, for: .navigationBar)
        .alert("Name your band", isPresented: $isRenaming) {
            TextField("Name", text: $draftName)
            Button("Save") { model.settings.bandName = AppSettings.cleanBandName(draftName) }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func connectionWord(_ connection: BandStatus.Connection) -> String {
        switch connection {
        case .bluetoothOff: return "BLUETOOTH OFF"
        case .searching: return "SEARCHING"
        case .connecting: return "CONNECTING"
        case .connected: return "CONNECTED"
        case .disconnected: return "DISCONNECTED"
        }
    }
}

/// Vertical battery: grey track, coloured fill from the bottom.
/// Green above 50%, orange from 20%, red below 20%.
struct BatteryBar: View {
    let indicator: BatteryIndicator
    var height: CGFloat = 60

    private var color: Color {
        switch indicator.level {
        case .high: return Theme.jade
        case .medium: return Theme.orange
        case .low: return Theme.crimson
        case .unknown: return Theme.mist
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Theme.hairline)
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(color)
                .frame(height: height * indicator.fill)
        }
        .frame(width: 14, height: height)
        .animation(.easeOut(duration: 0.6), value: indicator.fill)
    }
}

/// Two text tabs with a thin underline under the selected one.
private struct TabSwitcher: View {
    @Binding var selection: BandView.Tab

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 28) {
                ForEach(BandView.Tab.allCases, id: \.self) { tab in
                    Button {
                        withAnimation(.snappy) { selection = tab }
                    } label: {
                        VStack(spacing: 8) {
                            Text(tab.rawValue.uppercased())
                                .font(.system(size: 13, weight: .semibold))
                                .tracking(1.6)
                                .foregroundStyle(selection == tab ? Theme.paper : Theme.mist)
                            Rectangle()
                                .fill(selection == tab ? Theme.violet : Color.clear)
                                .frame(height: 2)
                        }
                        .fixedSize()
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("tab-\(tab.rawValue)")
                }
                Spacer()
            }
            RowDivider()
        }
    }
}

private struct StatusTab: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let status = model.band.status
        let broadcast = Binding(
            get: { model.settings.broadcastHeartRate },
            set: { model.setBroadcastHeartRate($0) }
        )

        VStack(alignment: .leading, spacing: 0) {
            ProfileRow(title: "Heart rate") { value(status.liveHeartRate.map { "\($0) bpm" }) }
            RowDivider()
            ProfileRow(title: "Beat gaps") {
                value(model.band.lastBeatGapsMs.isEmpty ? nil : model.band.lastBeatGapsMs.map { "\(Int($0.rounded())) ms" }.joined(separator: ", "))
            }
            RowDivider()
            ProfileRow(title: "Last data") { value(status.lastSync?.formatted(date: .omitted, time: .standard)) }
            RowDivider()
            ProfileRow(title: "Last synced") { value(model.lastSyncedLabel) }
            RowDivider()
            ProfileRow(title: "Broadcast heart rate") {
                Toggle("", isOn: broadcast).labelsHidden()
            }
            .accessibilityIdentifier("broadcastToggle")
            Text("Lets gym machines, Zwift and other compatible apps and devices read your heart rate straight from the band.")
                .font(.caption)
                .foregroundStyle(Theme.mist)
                .padding(.bottom, 20)

            HStack(spacing: 12) {
                Button("Reconnect") { model.band.reconnect() }
                    .buttonStyle(OutlineButtonStyle())
                ShareLink(item: model.packetLog.exportURL) {
                    Text("Export packet log")
                }
                .buttonStyle(OutlineButtonStyle())
            }
            .padding(.bottom, 24)

            Text("LATEST PACKETS").umbraLabelStyle().padding(.bottom, 6)
            if model.packetLog.recentLines.isEmpty {
                Text("Nothing yet").font(.subheadline).foregroundStyle(Theme.mist)
            }
            ForEach(Array(model.packetLog.recentLines.suffix(12).reversed().enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Theme.mist)
                    .lineLimit(2)
                    .padding(.vertical, 3)
            }
        }
    }

    private func value(_ text: String?) -> some View {
        Text(text ?? Format.missing).foregroundStyle(Theme.mist)
    }
}

private struct AdvancedTab: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let info = model.band.deviceInfo
        VStack(alignment: .leading, spacing: 0) {
            ProfileRow(title: "Device ID") { value(info["serial"] ?? model.band.savedIdentifier.map { String($0.prefix(8)) }) }
            RowDivider()
            ProfileRow(title: "Firmware") { value(info["firmware"]) }
                .accessibilityIdentifier("row-Firmware")
            RowDivider()
            ProfileRow(title: "Model") { value(info["model"]) }
            RowDivider()
            ProfileRow(title: "Hardware") { value(info["hardware"]) }
            RowDivider()

            DisabledAction(title: "Reboot band", icon: "arrow.clockwise")
            RowDivider()
            DisabledAction(title: "Erase band data", icon: "trash", isDestructive: true)
            Text("Not available yet. The band's commands for these haven't been decoded, and Umbra never sends a guessed command to your band. Export a packet log after the official app reboots the band, and these can be added.")
                .font(.caption)
                .foregroundStyle(Theme.mist)
                .padding(.top, 6)
        }
    }

    private func value(_ text: String?) -> some View {
        Text(text ?? Format.missing).foregroundStyle(Theme.mist).textSelection(.enabled)
    }
}

private struct DisabledAction: View {
    let title: String
    let icon: String
    var isDestructive = false

    var body: some View {
        HStack {
            Image(systemName: icon).frame(width: 20)
            Text(title)
            Spacer()
            Text("Soon").font(.caption).foregroundStyle(Theme.mist)
        }
        .font(.system(size: 16))
        .foregroundStyle((isDestructive ? Theme.crimson : Theme.paper).opacity(0.4))
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Not available yet")
    }
}

struct OutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Theme.paper)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .overlay(Capsule().stroke(Theme.hairline, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
