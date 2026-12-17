import SwiftUI
import UmbraKit

/// Umbra's look: black ink, clean white and small ring-blue accents.
/// Recovery keeps the familiar green / yellow / red meaning, in softer tones.
enum Theme {
    static let ink = Color(hex: 0x0E0F12)
    static let card = Color(hex: 0x16181D)
    static let cardRaised = Color(hex: 0x1E2127)
    static let hairline = Color(hex: 0x2A2E35)
    static let paper = Color(hex: 0xEEEEF2)
    static let mist = Color(hex: 0x8A8C96)
    /// The one accent colour, used sparingly.
    /// Glowing ring blue: the one accent colour.
    static let accent = Color(hex: 0x3FB6F5)

    static let jade = Color(hex: 0x5FB49C)
    /// Bright green for "band connected" dots, like WHOOP's.
    static let connected = Color(hex: 0x3DDC84)
    static let amber = Color(hex: 0xE2B04A)
    static let orange = Color(hex: 0xE8893A)
    static let crimson = Color(hex: 0xD64B5A)
    static let moon = Color(hex: 0xC4C7D4)
    static let indigo = Color(hex: 0x6F8FE8)

    static func recovery(_ zone: RecoveryZone?) -> Color {
        switch zone {
        case .green: return jade
        case .yellow: return amber
        case .red: return crimson
        case nil: return mist
        }
    }

    static func ring(_ kind: DashboardState.Ring.Kind) -> Color {
        switch kind {
        case .sleep: return moon
        case .recovery(let zone): return recovery(zone)
        case .strain: return indigo
        }
    }

    static func stress(_ value: Double) -> Color {
        switch StressMonitor.level(for: value) {
        case .low: return jade
        case .medium: return amber
        case .high: return crimson
        }
    }

    static let cornerRadius: CGFloat = 18
    static let spacing: CGFloat = 16
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

extension Font {
    /// Roman serif for numbers and titles — the European half of the brand.
    static func umbraNumber(_ size: CGFloat) -> Font {
        .system(size: size, weight: .semibold, design: .serif)
    }

    /// Small spaced-out capitals for labels.
    static let umbraLabel = Font.system(size: 11, weight: .semibold, design: .default)
    /// Montserrat: the free, open-licence look-alike of Proxima Nova, the typeface WHOOP's app uses.
    static func umbraWide(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        let name: String
        switch weight {
        case .medium, .regular, .light: name = "Montserrat-Medium"
        case .semibold: name = "Montserrat-SemiBold"
        default: name = "Montserrat-Bold"
        }
        return Font.custom(name, size: size)
    }
}

extension View {
    /// The standard card: dark surface, soft corners, thin outline.
    func umbraCard() -> some View {
        padding(Theme.spacing)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                    .stroke(Theme.hairline, lineWidth: 0.5)
            )
    }

    func umbraLabelStyle() -> some View {
        font(.umbraLabel)
            .tracking(1.6)
            .foregroundStyle(Theme.mist)
    }
}
