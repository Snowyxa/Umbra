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
                        Text(initials)
                            .font(.system(size: 13, weight: .semibold, design: .serif))
                            .foregroundStyle(Theme.paper)
                            .frame(width: 34, height: 34)
                            .background(Theme.card, in: Circle())
                            .overlay(Circle().stroke(Theme.vermilion.opacity(0.7), lineWidth: 1))
                        HStack(spacing: 3) {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(streak > 0 ? Theme.vermilion : Theme.mist)
                            Text("\(streak)")
                                .font(.umbraNumber(14))
                                .foregroundStyle(Theme.paper)
                        }
                    }
                }
                .accessibilityLabel("Profile, streak \(streak) days")
                .accessibilityIdentifier("profileButton")

                Spacer()

                Button(action: onBand) {
                    BandBatteryIcon(indicator: battery, isConnected: isConnected)
                }
                .accessibilityLabel("Band, battery \(battery.label)")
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

/// A small drawing of the band with its battery level inside, plus the percentage.
struct BandBatteryIcon: View {
    let indicator: BatteryIndicator
    let isConnected: Bool

    private var fillColor: Color {
        switch indicator.level {
        case .low: return Theme.ember
        case .unknown: return Theme.mist
        default: return Theme.paper
        }
    }

    var body: some View {
        HStack(spacing: 6) {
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
                        .frame(width: 9, height: max(1.5, 13 * indicator.fill))
                }
                .frame(width: 9, height: 13)
            }
            .overlay(alignment: .topTrailing) {
                if indicator.isCharging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 8))
                        .foregroundStyle(Theme.amber)
                        .offset(x: 6, y: -2)
                }
            }

            Text(indicator.label)
                .font(.system(size: 13, weight: .semibold).monospacedDigit())
                .foregroundStyle(isConnected ? Theme.paper : Theme.mist)
        }
    }
}
