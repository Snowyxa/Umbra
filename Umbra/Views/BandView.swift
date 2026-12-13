import SwiftUI
import UmbraKit

/// Device settings, laid out like WHOOP's: close button, title and info button on top;
/// connection, band name and last sync; Status and Advanced tabs.
/// Status keeps it calm: the band, its battery and the broadcast switch. Everything else is in Advanced.
struct BandView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var tab: Tab = .status
    @State private var isRenaming = false
    @State private var draftName = ""
    @State private var showInfo = false

    enum Tab: String, CaseIterable {
        case status = "Status"
        case advanced = "Advanced"
    }

    var body: some View {
        let status = model.band.status
        let isConnected = status.connection == .connected

        VStack(alignment: .leading, spacing: 0) {
            // Top bar: purple X, title, info.
            ZStack {
                Text("DEVICE SETTINGS")
                    .font(.system(size: 15, weight: .semibold))
                    .tracking(2.4)
                    .foregroundStyle(Theme.paper)
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(Theme.violet)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Close")
                    .accessibilityIdentifier("closeBand")
                    Spacer()
                    Button { showInfo = true } label: {
                        Image(systemName: "info")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.paper)
                            .frame(width: 34, height: 34)
                            .overlay(Circle().stroke(Theme.paper, lineWidth: 1.5))
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Device and battery information")
                    .accessibilityIdentifier("bandInfoButton")
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)

            // Connection + name on the left, last sync on the right.
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(isConnected ? "CONNECTED TO" : connectionWord(status.connection))
                        .font(.umbraLabel)
                        .tracking(1.6)
                        .foregroundStyle(isConnected ? Theme.jade : Theme.crimson)
                    Button {
                        draftName = model.settings.bandName
                        isRenaming = true
                    } label: {
                        HStack(spacing: 8) {
                            Text(model.settings.bandName.uppercased())
                                .font(.system(size: 20, weight: .semibold))
                                .tracking(1.4)
                                .foregroundStyle(Theme.paper)
                                .lineLimit(1)
                            Image(systemName: "pencil")
                                .font(.system(size: 14))
                                .foregroundStyle(Theme.mist)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("bandName")
                }
                Spacer()
                HStack(spacing: 10) {
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("LAST SYNC").umbraLabelStyle()
                        Text(model.lastSyncedLabel)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.paper)
                    }
                    Image(systemName: cloudSymbol)
                        .font(.system(size: 24))
                        .foregroundStyle(Theme.paper)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("lastSync")
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)

            TabSwitcher(selection: $tab)
                .padding(.horizontal, 24)
                .padding(.top, 20)

            switch tab {
            case .status: StatusTab()
            case .advanced: AdvancedTab()
            }
        }
        .background(Theme.ink.ignoresSafeArea())
        .alert("Name your band", isPresented: $isRenaming) {
            TextField("Name", text: $draftName)
            Button("Save") { model.settings.bandName = AppSettings.cleanBandName(draftName) }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $showInfo) {
            BandInfoSheet()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.card)
        }
    }

    /// Cloud with a check when caught up, a cross otherwise (same as the pull-down banner).
    private var cloudSymbol: String {
        switch model.syncStatus.state {
        case .caughtUp: return "checkmark.icloud"
        case .behind, .never: return "xmark.icloud"
        }
    }

    private func connectionWord(_ connection: BandStatus.Connection) -> String {
        switch connection {
        case .bluetoothOff: return "BLUETOOTH OFF"
        case .searching: return "SEARCHING"
        case .connecting: return "CONNECTING"
        case .connected: return "CONNECTED TO"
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
            Capsule(style: .continuous)
                .fill(Theme.hairline)
            Capsule(style: .continuous)
                .fill(color)
                .frame(height: height * indicator.fill)
        }
        .frame(width: 8, height: height)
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

/// Just the band, its battery and the broadcast switch, like WHOOP.
private struct StatusTab: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let status = model.band.status
        let battery = BatteryIndicator(percent: status.batteryPercent, isCharging: status.isCharging)
        let broadcast = Binding(
            get: { model.settings.broadcastHeartRate },
            set: { model.setBroadcastHeartRate($0) }
        )

        VStack(spacing: 0) {
            Spacer(minLength: 12)
            HStack(alignment: .bottom, spacing: 0) {
                // The band bleeds a little off the left edge, like WHOOP's.
                Image("BandArt")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 280, height: 280)
                    .padding(.leading, -44)
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
                HStack(alignment: .bottom, spacing: 14) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(battery.label)
                            .font(.umbraNumber(44))
                            .foregroundStyle(Theme.paper)
                        if battery.isCharging {
                            Label("Charging", systemImage: "bolt.fill")
                                .font(.caption)
                                .foregroundStyle(Theme.amber)
                        }
                        Text("WHOOP 5.0")
                            .font(.system(size: 12, weight: .semibold))
                            .tracking(1.6)
                            .foregroundStyle(Theme.mist)
                            .fixedSize()
                    }
                    BatteryBar(indicator: battery, height: 150)
                }
                .padding(.bottom, 30)
                .accessibilityElement(children: .combine)
            }
            .padding(.horizontal, 24)
            .accessibilityIdentifier("bandHeader")
            Spacer(minLength: 12)

            HStack(spacing: 14) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 17))
                    .foregroundStyle(Theme.paper)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.violet))
                    .padding(4)
                    .background(Circle().fill(Theme.violet.opacity(0.18)))
                VStack(alignment: .leading, spacing: 3) {
                    Text("BROADCAST HEART RATE")
                        .font(.system(size: 13, weight: .semibold))
                        .tracking(0.8)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(Theme.paper)
                    Text("TO COMPATIBLE APPS & DEVICES")
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(0.8)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(Theme.mist)
                }
                Spacer(minLength: 8)
                Toggle("", isOn: broadcast)
                    .labelsHidden()
                    .tint(Theme.violet)
                    .accessibilityIdentifier("broadcastToggle")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(.horizontal, 24)
            .padding(.bottom, 28)
        }
    }
}

/// Everything technical: device details, connection tools, packets, and the band actions.
private struct AdvancedTab: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let info = model.band.deviceInfo
        let status = model.band.status
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("DEVICE").umbraLabelStyle().padding(.top, 20)
                ProfileRow(title: "Device ID") { value(info["serial"] ?? model.band.savedIdentifier.map { String($0.prefix(8)) }) }
                RowDivider()
                ProfileRow(title: "Firmware") { value(info["firmware"]) }
                    .accessibilityIdentifier("row-Firmware")
                RowDivider()
                ProfileRow(title: "Model") { value(info["model"]) }
                RowDivider()
                ProfileRow(title: "Hardware") { value(info["hardware"]) }
                RowDivider()

                Text("LIVE").umbraLabelStyle().padding(.top, 24)
                ProfileRow(title: "Heart rate") { value(status.liveHeartRate.map { "\($0) bpm" }) }
                RowDivider()
                ProfileRow(title: "Beat gaps") {
                    value(model.band.lastBeatGapsMs.isEmpty ? nil : model.band.lastBeatGapsMs.map { "\(Int($0.rounded())) ms" }.joined(separator: ", "))
                }
                RowDivider()
                ProfileRow(title: "Last data") { value(status.lastSync?.formatted(date: .omitted, time: .standard)) }
                RowDivider()

                Text("BAND").umbraLabelStyle().padding(.top, 24)
                DisabledAction(title: "Reboot band", icon: "arrow.clockwise")
                RowDivider()
                DisabledAction(title: "Erase band data", icon: "trash", isDestructive: true)
                Text("Not available yet. The band's commands for these haven't been decoded, and Umbra never sends a guessed command to your band.")
                    .font(.caption)
                    .foregroundStyle(Theme.mist)
                    .padding(.top, 6)

                HStack(spacing: 12) {
                    Button("Reconnect") { model.band.reconnect() }
                        .buttonStyle(OutlineButtonStyle())
                    ShareLink(item: model.packetLog.exportURL) {
                        Text("Export packet log")
                    }
                    .buttonStyle(OutlineButtonStyle())
                }
                .padding(.top, 24)

                Text("LATEST PACKETS").umbraLabelStyle().padding(.top, 24).padding(.bottom, 6)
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
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
    }

    private func value(_ text: String?) -> some View {
        Text(text ?? Format.missing).foregroundStyle(Theme.mist).textSelection(.enabled)
    }
}

/// The (i) sheet: what the band is and how its battery is doing.
private struct BandInfoSheet: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let info = model.band.deviceInfo
        let status = model.band.status
        let battery = BatteryIndicator(percent: status.batteryPercent, isCharging: status.isCharging)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Device & battery")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Theme.paper)
                    .padding(.top, 28)

                Text("DEVICE").umbraLabelStyle().padding(.top, 20)
                ProfileRow(title: "Name") { value(model.settings.bandName) }
                RowDivider()
                ProfileRow(title: "Model") { value(info["model"] ?? "WHOOP 5.0") }
                RowDivider()
                ProfileRow(title: "Firmware") { value(info["firmware"]) }
                RowDivider()
                ProfileRow(title: "Serial") { value(info["serial"]) }
                RowDivider()

                Text("BATTERY").umbraLabelStyle().padding(.top, 24)
                ProfileRow(title: "Level") { value(status.batteryPercent == nil ? nil : battery.label) }
                RowDivider()
                ProfileRow(title: "Charging") { value(status.batteryPercent == nil ? nil : (battery.isCharging ? "Yes" : "No")) }
                RowDivider()
                Text("A full charge lasts about 14 days. Below 20% the bar turns red, so charge it soon.")
                    .font(.caption)
                    .foregroundStyle(Theme.mist)
                    .padding(.top, 8)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .accessibilityIdentifier("bandInfo")
    }

    private func value(_ text: String?) -> some View {
        Text(text ?? Format.missing).foregroundStyle(Theme.mist)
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
