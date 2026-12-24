import SwiftUI
import UmbraKit

/// Top bar: profile + streak (left), ‹ TODAY › (middle), band battery (right).
struct HeaderBar: View {
    let initials: String
    let streak: Int
    let title: String
    let canGoForward: Bool
    let battery: BatteryIndicator
    /// Connected, or getting the connection back (see `SyncStatus.Link`).
    let isConnected: Bool
    /// Green = synced, orange = a real gap is being filled, red = no band.
    let dot: SyncStatus.Dot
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
                    BandBatteryIcon(indicator: battery, isConnected: isConnected, dot: dot)
                }
                .accessibilityLabel(isConnected ? "Band connected, \(dot == .syncing ? "syncing, " : "")battery \(battery.label)\(battery.isCharging ? ", charging" : "")" : "Band not connected")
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
/// green when the band is synced, plain orange while a real gap is filled, red when it isn't connected.
struct BandBatteryIcon: View {
    let indicator: BatteryIndicator
    let isConnected: Bool
    let dot: SyncStatus.Dot

    private var dotColor: Color {
        switch dot {
        case .synced: return Theme.connected
        case .syncing: return Theme.orange
        case .disconnected: return Theme.crimson
        }
    }

    private var isCharging: Bool { indicator.isCharging && isConnected }

    private var fillColor: Color {
        if isCharging { return Theme.connected }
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
                        .frame(width: 9, height: isConnected ? max(isCharging ? 3 : 1.5, 13 * indicator.fill) : 0)
                        .chargingGlow(isCharging)
                }
                .frame(width: 9, height: 13)
            }
            .overlay(alignment: .topTrailing) {
                // One calm dot that melts from one colour into the other. Nothing turns here:
                // the pull-down box has the moving part.
                Circle()
                    .fill(dotColor)
                    .frame(width: 8, height: 8)
                    .overlay(Circle().stroke(Theme.ink, lineWidth: 1.5))
                    .animation(.easeInOut(duration: 0.7), value: dot)
                    .offset(x: 5, y: -1)
                    .accessibilityIdentifier(dot == .synced ? "dot-connected" : dot == .syncing ? "dot-syncing" : "dot-disconnected")
            }
        }
    }
}

extension View {
    /// Charging: the battery itself turns green (at the call site) and slowly breathes. No extra signs.
    func chargingGlow(_ isCharging: Bool) -> some View {
        modifier(ChargingGlow(isCharging: isCharging))
    }
}

private struct ChargingGlow: ViewModifier {
    let isCharging: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if isCharging, !reduceMotion, !AppModel.isUITesting {
            content.phaseAnimator([1.0, 0.45]) { view, opacity in
                view.opacity(opacity)
            } animation: { _ in
                .easeInOut(duration: 1.5)
            }
        } else {
            content
        }
    }
}
