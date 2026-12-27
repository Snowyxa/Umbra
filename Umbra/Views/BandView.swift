import SwiftUI
import UmbraKit

/// Device settings, laid out like WHOOP's: close button, title and info button on top;
/// connection, band name and last sync; then the band, its battery and the broadcast switch.
/// Everything you rarely need is behind the Advanced row.
struct BandView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var isRenaming = false
    @State private var draftName = ""
    @State private var showInfo = false

    var body: some View {
        let status = model.band.status

        VStack(alignment: .leading, spacing: 0) {
            // Top bar: blue X, title, info.
            ZStack {
                Text("DEVICE SETTINGS")
                    .font(.umbraWide(13))
                    .tracking(1.6)
                    .foregroundStyle(Theme.paper)
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Close")
                    .accessibilityIdentifier("closeBand")
                    Spacer()
                    Button { showInfo = true } label: {
                        Image(systemName: "info")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.paper)
                            .frame(width: 24, height: 24)
                            .overlay(Circle().stroke(Theme.paper, lineWidth: 1.3))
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
                    Text(connectionWord(status.connection))
                        .font(.umbraLabel)
                        .tracking(1.6)
                        .foregroundStyle(connectionColor)
                    Button {
                        draftName = model.settings.bandName
                        isRenaming = true
                    } label: {
                        HStack(spacing: 8) {
                            Text(model.settings.bandName.uppercased())
                                .font(.umbraWide(19))
                                .tracking(1.9)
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
                    Image(systemName: cloud.symbol)
                        .font(.system(size: 24))
                        .foregroundStyle(cloud.color)
                        .contentTransition(.symbolEffect(.replace))
                        .animation(.easeInOut(duration: 0.4), value: model.syncStatus.cloud)
                        .accessibilityLabel(cloud.label)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("lastSync")
            }
            .padding(.horizontal, 24)
            .padding(.top, 28)

            StatusSection(isCovered: showInfo)
        }
        .background(Theme.ink.ignoresSafeArea())
        .alert("Name your band", isPresented: $isRenaming) {
            TextField("Name", text: $draftName)
            Button("Save") { model.settings.bandName = AppSettings.cleanBandName(draftName) }
            Button("Cancel", role: .cancel) {}
        }
        .fullScreenCover(isPresented: $showInfo) {
            BandInfoPage()
        }
    }

    /// Green check: all in. Orange exclamation mark: still catching up. Red cross: no band.
    private var cloud: (symbol: String, color: Color, label: String) {
        switch model.syncStatus.cloud {
        case .good: return ("checkmark.icloud.fill", Theme.connected, "Synced")
        case .behind: return ("exclamationmark.icloud.fill", Theme.orange, "Catching up")
        case .disconnected: return ("xmark.icloud.fill", Theme.crimson, "Band not connected")
        }
    }

    private var connectionColor: Color {
        switch model.band.link {
        case .connected: return Theme.jade
        case .reconnecting: return Theme.mist
        case .disconnected: return Theme.crimson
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
/// Green above 50%, orange from 20%, red below 20%. Charging: green, and it slowly breathes.
struct BatteryBar: View {
    let indicator: BatteryIndicator
    var height: CGFloat = 60

    private var color: Color {
        if indicator.isCharging { return Theme.jade }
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
                .chargingGlow(indicator.isCharging)
        }
        .frame(width: 8, height: height)
        .animation(.easeOut(duration: 0.6), value: indicator.fill)
    }
}

/// Just the band, its battery and the broadcast switch, like WHOOP.
private struct StatusSection: View {
    /// The info page lies over this one.
    let isCovered: Bool
    @Environment(AppModel.self) private var model
    @State private var showAdvanced = false
    @State private var confirmBroadcast = false

    var body: some View {
        let status = model.band.status
        let battery = BatteryIndicator(percent: status.batteryPercent, isCharging: status.isCharging)
        let broadcast = Binding(
            get: { model.settings.broadcastHeartRate },
            // Switching it on asks first: it costs a lot of band battery, and nobody sees that coming.
            set: { if $0 { confirmBroadcast = true } else { model.setBroadcastHeartRate(false) } }
        )

        VStack(spacing: 0) {
            Spacer(minLength: 12)
            // Two layers, so a wide "100%" never pushes the band aside.
            ZStack(alignment: .bottomTrailing) {
                // The dots take up the middle 83% of this square at every angle: pulled left by the empty edge,
                // the band stays right of the page's margin all the way round.
                BandSpinner(isCovered: isCovered || showAdvanced)
                    .frame(width: 260, height: 260)
                    .padding(.leading, -22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityHidden(true)
                HStack(alignment: .bottom, spacing: 10) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(battery.label)
                            .font(.umbraNumber(44))
                            .foregroundStyle(Theme.paper)
                            .fixedSize()
                        Text(battery.isCharging ? "CHARGING" : "WHOOP 5.0")
                            .font(.system(size: 12, weight: .semibold))
                            .tracking(1.6)
                            .foregroundStyle(battery.isCharging ? Theme.jade : Theme.mist)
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
                    .background(Circle().fill(Theme.accent))
                    .padding(4)
                    .background(Circle().fill(Theme.accent.opacity(0.18)))
                VStack(alignment: .leading, spacing: 3) {
                    Text("BROADCAST HEART RATE")
                        .font(.umbraWide(12))
                        .tracking(0.6)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(Theme.paper)
                    Text(broadcast.wrappedValue ? "ON: DRAINS YOUR BAND FASTER" : "FOR GYM MACHINES · USES MORE BATTERY")
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(0.8)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(broadcast.wrappedValue ? Theme.amber : Theme.mist)
                }
                Spacer(minLength: 8)
                Toggle("", isOn: broadcast)
                    .labelsHidden()
                    .tint(Theme.accent)
                    .accessibilityIdentifier("broadcastToggle")
                    .alert("Broadcast heart rate?", isPresented: $confirmBroadcast) {
                        Button("Turn on") { model.setBroadcastHeartRate(true) }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Gym machines and other apps can then read your heart rate from the band. It drains the band's battery faster, so turn it off after your workout. Umbra itself doesn't need it.")
                    }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(.horizontal, 24)

            Button { showAdvanced = true } label: {
                TrainingRow(symbol: "wrench.and.screwdriver", title: "Advanced", detail: "Pairing, alarm vibration, firmware", done: false)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .padding(.bottom, 20)
            .accessibilityIdentifier("bandAdvanced")
        }
        .fullScreenCover(isPresented: $showAdvanced) { AdvancedPage() }
    }
}

/// The Advanced page: device ID and firmware up top, then big action cards with a line under each.
private struct AdvancedPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var confirmUnpair = false
    @State private var showFirmware = false

    var body: some View {
        let info = model.band.deviceInfo
        VStack(spacing: 0) {
        BackBar(title: "ADVANCED") { dismiss() }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 0) {
                    Spacer()
                    InfoStat(icon: "applewatch.side.right", title: "DEVICE ID",
                             value: info["serial"] ?? model.band.savedIdentifier.map { String($0.prefix(8)).uppercased() })
                    Spacer()
                    InfoStat(icon: "cpu", title: "FIRMWARE", value: info["firmware"])
                        .accessibilityIdentifier("row-Firmware")
                    Spacer()
                }
                .padding(.top, 36)
                .padding(.bottom, 40)

                ActionCard(icon: "plus.circle", title: "PAIR A BAND",
                           detail: "Find your WHOOP and connect it to Umbra. This replaces the band Umbra remembers.") {
                    model.band.pairNew()
                }
                ActionCard(icon: "minus.circle", title: "UNPAIR BAND",
                           detail: "Forget your band in Umbra and end the Bluetooth connection. Your recorded data stays on your phone.") {
                    confirmUnpair = true
                }
                AlarmVibrationCard()
                ActionCard(icon: "bell.slash", title: "STOP VIBRATION",
                           detail: "Stops the band buzzing, from a test or a real alarm.",
                           isEnabled: model.band.status.connection == .connected) {
                    model.stopBandAlarm()
                }
                ShareLink(item: model.packetLog.exportURL) {
                    ActionCardLabel(icon: "square.and.arrow.up", title: "EXPORT PACKET LOG")
                }
                .buttonStyle(.plain)
                CardDetail(text: "Share the raw Bluetooth messages from your band. Useful for decoding new band features.")
                ActionCard(icon: "cpu", title: "INSTALL FIRMWARE IMAGE",
                           detail: "Flash a firmware image you supply onto the band. Umbra can't check the file, and a downgrade isn't proven to work or to bring data back. Flashing can brick the band.") {
                    showFirmware = true
                }
                ActionCard(icon: "arrow.clockwise", title: "REBOOT BAND",
                           detail: "Coming later. Umbra never sends a command to your band that hasn't been decoded.",
                           isEnabled: false) {}
                ActionCard(icon: "trash", title: "ERASE BAND DATA",
                           detail: "Coming later, for the same reason.", isEnabled: false) {}
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        }
        .background(Theme.ink.ignoresSafeArea())
        .confirmationDialog("Unpair your band?", isPresented: $confirmUnpair, titleVisibility: .visible) {
            Button("Unpair", role: .destructive) { model.band.unpair() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Umbra stops connecting to it until you pair again.")
        }
        .fullScreenCover(isPresented: $showFirmware) {
            FirmwareFlashView()
        }
    }
}

/// Icon, small caps title and value, centred (Device ID, Firmware).
private struct InfoStat: View {
    let icon: String
    let title: String
    let value: String?

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Theme.mist)
                .frame(height: 40)
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .tracking(1.6)
                .foregroundStyle(Theme.mist)
            Text(value ?? Format.missing)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.paper)
                .textSelection(.enabled)
        }
        .frame(minWidth: 130)
        .accessibilityElement(children: .combine)
    }
}

private struct ActionCard: View {
    let icon: String
    let title: String
    let detail: String
    var isEnabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ActionCardLabel(icon: icon, title: title)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityIdentifier("card-\(title)")
        CardDetail(text: detail).opacity(isEnabled ? 1 : 0.6)
    }
}

private struct ActionCardLabel: View {
    let icon: String
    let title: String

    var body: some View {
        HStack(spacing: 20) {
            Image(systemName: icon)
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(Theme.accent)
                .frame(width: 32)
            Text(title)
                .font(.umbraWide(14))
                .tracking(1.2)
                .foregroundStyle(Theme.paper)
            Spacer()
        }
        .padding(.horizontal, 24)
        .frame(height: 68)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .contentShape(Rectangle())
    }
}

private struct CardDetail: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.umbraWide(14, .semibold))
            .foregroundStyle(Theme.mist)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 28)
    }
}

/// The (i) page: a full screen like WHOOP's "Device & battery".
private struct BandInfoPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let info = model.band.deviceInfo
        let status = model.band.status
        let battery = BatteryIndicator(percent: status.batteryPercent, isCharging: status.isCharging)

        VStack(spacing: 0) {
            PageHeader(title: "DEVICE & BATTERY", id: "closeInfo") { dismiss() }

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Check the battery level")
                        .font(.umbraWide(24, .semibold))
                        .foregroundStyle(Theme.paper)
                        .padding(.top, 36)

                    BandArtImage()
                        .frame(maxWidth: 300)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 28)
                        .accessibilityHidden(true)

                    Text("Double tap the top of your band. Its light shows how full the battery is.")
                        .font(.umbraWide(16, .semibold))
                        .foregroundStyle(Theme.mist)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 22)

                    LegendRow(color: Theme.jade, text: "High: 50% to 100%")
                    LegendRow(color: Theme.orange, text: "Medium: 20% to 50%")
                    LegendRow(color: Theme.crimson, text: "Low: under 20%")

                    Text("Your band")
                        .font(.umbraWide(24, .semibold))
                        .foregroundStyle(Theme.paper)
                        .padding(.top, 48)
                        .padding(.bottom, 12)
                    InfoLine(title: "Battery", value: status.batteryPercent == nil ? nil : battery.label + (battery.isCharging ? ", charging" : ""))
                    RowDivider()
                    InfoLine(title: "Name", value: model.settings.bandName)
                    RowDivider()
                    InfoLine(title: "Model", value: info["model"] ?? "WHOOP 5.0")
                    RowDivider()
                    InfoLine(title: "Firmware", value: info["firmware"])
                    RowDivider()
                    InfoLine(title: "Band memory", value: model.band.isDownloadingHistory
                        ? "Downloading… \(model.band.historyReadings) readings"
                        : model.band.historyAccess.label)
                    if let problem = model.band.historyProblem {
                        Text("The last download broke off: \(problem). Umbra tries again by itself.")
                            .font(.footnote)
                            .foregroundStyle(Theme.mist)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.bottom, 12)
                    }
                    RowDivider()
                    InfoLine(title: "Serial", value: info["serial"])

                    Text((model.band.batteryPace.daysPerCharge ?? model.band.batteryLog.average?.days).map {
                        "At this pace a full charge lasts about \(Int($0.rounded())) days. WHOOP says 14."
                    } ?? "WHOOP says a full charge lasts 14 days. After about a day of wearing it, you see here how long yours lasts.")
                        .font(.footnote)
                        .foregroundStyle(Theme.mist)
                        .padding(.top, 16)
                    if let use = model.band.bandUse.summary(now: Date()) {
                        Text("Since the last charge: \(use).")
                            .font(.footnote)
                            .foregroundStyle(Theme.mist)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 8)
                    }
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.ink.ignoresSafeArea())
    }
}

private struct LegendRow: View {
    let color: Color
    let text: String
    var body: some View {
        HStack(spacing: 18) {
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 30, height: 14)
            Text(text).font(.umbraWide(15, .semibold)).foregroundStyle(Theme.paper)
        }
        .padding(.vertical, 8)
    }
}

private struct InfoLine: View {
    let title: String
    let value: String?
    var body: some View {
        ProfileRow(title: title) {
            Text(value ?? Format.missing).foregroundStyle(Theme.mist).textSelection(.enabled)
        }
    }
}
