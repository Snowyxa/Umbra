import SwiftUI
import UmbraKit

/// Top bar: profile + streak (left), ‹ TODAY › (middle), band battery (right).
struct HeaderBar: View {
    let initials: String
    let streak: Int
    let title: String
    let canGoForward: Bool
    let battery: BatteryIndicator
    let isConnected: Bool
    /// Connected but the band still has data to send: orange dot with a turning ring, like WHOOP.
    var isSyncing = false
    let onProfile: () -> Void
    let onBack: () -> Void
    let onTitle: () -> Void
    let onForward: () -> Void
    let onBand: () -> Void

    var body: some View {
        ZStack {
            HStack {
                Button(action: onProfile) {
                    HStack(spacing: 8) {
                        ProfileAvatar(initials: initials, size: 34)
                            .allowsHitTesting(false)
                        HStack(spacing: 3) {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(streak > 0 ? Theme.accent : Theme.mist)
                            Text("\(streak)")
                                .font(.umbraNumber(14))
                                .foregroundStyle(Theme.paper)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("Profile, streak \(streak) days")
                .accessibilityIdentifier("profileButton")

                Spacer()

                Button(action: onBand) {
                    BandBatteryIcon(indicator: battery, isConnected: isConnected, isSyncing: isSyncing)
                }
                .accessibilityLabel(isConnected ? (isSyncing ? "Band connected, syncing, battery \(battery.label)" : "Band connected, battery \(battery.label)") : "Band not connected")
                .accessibilityIdentifier("bandButton")
            }

            HStack(spacing: 14) {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 28, height: 28)
                }
                .accessibilityLabel("Previous day")
                .accessibilityIdentifier("previousDayButton")

                Button(action: onTitle) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .tracking(1.8)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .accessibilityLabel("\(title). Open calendar")
                .accessibilityIdentifier("dayTitleButton")

                Button(action: onForward) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 28, height: 28)
                }
                .disabled(!canGoForward)
                .opacity(canGoForward ? 1 : 0.25)
                .accessibilityLabel("Next day")
                .accessibilityIdentifier("nextDayButton")
            }
            .foregroundStyle(Theme.paper)
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
    }
}

/// Battery percentage, then a small band drawing with a status dot like WHOOP's:
/// green when the band is connected and synced, orange while it still has data to send, red when it isn't connected.
struct BandBatteryIcon: View {
    let indicator: BatteryIndicator
    let isConnected: Bool
    var isSyncing = false
    @State private var spin = false

    private var dot: SyncStatus.Dot { .make(connected: isConnected, bandHasMore: isSyncing) }
    private var dotColor: Color {
        switch dot {
        case .synced: return Theme.connected
        case .syncing: return Theme.orange
        case .disconnected: return Theme.crimson
        }
    }

    private var fillColor: Color {
        switch indicator.level {
        case .low: return Theme.crimson
        case .unknown: return Theme.mist
        default: return Theme.paper
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(isConnected ? indicator.label : "--%")
                .font(.system(size: 14, weight: .semibold).monospacedDigit())
                .foregroundStyle(isConnected ? Theme.paper : Theme.mist)

            ZStack {
                // Strap
                Capsule()
                    .fill(Theme.hairline)
                    .frame(width: 9, height: 30)
                // Sensor body
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Theme.card)
                    .frame(width: 15, height: 19)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .stroke(isConnected ? Theme.paper : Theme.mist, lineWidth: 1.2)
                    )
                // Charge level
                VStack {
                    Spacer(minLength: 0)
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(fillColor)
                        .frame(width: 9, height: isConnected ? max(1.5, 13 * indicator.fill) : 0)
                }
                .frame(width: 9, height: 13)
            }
            .overlay(alignment: .topTrailing) {
                ZStack {
                    Circle()
                        .fill(dotColor)
                        .frame(width: 8, height: 8)
                        .overlay(Circle().stroke(Theme.ink, lineWidth: 1.5))
                    if dot == .syncing {
                        // A turning ring while data comes in.
                        Circle()
                            .trim(from: 0, to: 0.7)
                            .stroke(Theme.orange, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                            .frame(width: 13, height: 13)
                            .rotationEffect(.degrees(spin ? 360 : 0))
                            .animation(.linear(duration: 1).repeatForever(autoreverses: false), value: spin)
                            .onAppear { spin = true }
                            .onDisappear { spin = false }
                    }
                }
                .offset(x: 5, y: -1)
                .accessibilityIdentifier(dot == .synced ? "dot-connected" : dot == .syncing ? "dot-syncing" : "dot-disconnected")
            }
            .overlay(alignment: .bottomTrailing) {
                if indicator.isCharging && isConnected {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 8))
                        .foregroundStyle(Theme.amber)
                        .offset(x: 6, y: 2)
                }
            }
        }
    }
}
