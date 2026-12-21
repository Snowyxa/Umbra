import SwiftUI
import UmbraKit

/// Umbra's look, taken from the app icon (the blade, Ice): blue-black ink, ice white and
/// small ice-blue accents. Recovery keeps the familiar green / yellow / red meaning, in softer tones.
enum Theme {
    static let ink = Color(hex: 0x0B1218)
    static let card = Color(hex: 0x0F171D)
    static let cardRaised = Color(hex: 0x17222A)
    static let hairline = Color(hex: 0x1C2830)
    static let paper = Color(hex: 0xEAF4F8)
    static let mist = Color(hex: 0x8A9BA4)
    /// Ice blue, the edge of light on the blade: the one accent colour, used sparingly.
    static let accent = Color(hex: 0x7FE0FF)

    static let jade = Color(hex: 0x5FB49C)
    /// Bright green for "band connected" dots, like WHOOP's.
    static let connected = Color(hex: 0x3DDC84)
    static let amber = Color(hex: 0xE2B04A)
    static let orange = Color(hex: 0xE8893A)
    static let crimson = Color(hex: 0xD64B5A)
    /// Sleep: a soft light blue, like WHOOP's sleep colour, so it stands out from the dark page.
    static let moon = Color(hex: 0x8CB8E0)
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

    static let cornerRadius: CGFloat = 22
    /// Space between sections. Generous on purpose: calm apps (Oura, Bevel, Gentler Streak) let things breathe.
    static let spacing: CGFloat = 22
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
        // Condensed bold sans, like the DIN numbers in WHOOP (the serif ones looked odd).
        .system(size: size, weight: .bold).width(.condensed).monospacedDigit()
    }

    /// Small spaced-out capitals for labels.
    static let umbraLabel = Font.system(size: 11, weight: .semibold, design: .default)
    /// Montserrat: the free, open-licence look-alike of Proxima Nova, the typeface WHOOP's app uses.
    /// The name "umbra": smooth, round Comfortaa, written in lowercase. Same on the startup screen and Profile.
    static func umbraName(_ size: CGFloat) -> Font { .custom("Comfortaa-Medium", size: size) }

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
    /// The standard card: a soft, barely lifted surface with no outline, so pages read as one calm
    /// surface instead of a stack of boxes.
    func umbraCard() -> some View {
        padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
    }

    func umbraLabelStyle() -> some View {
        font(.umbraLabel)
            .tracking(1.6)
            .foregroundStyle(Theme.mist)
    }
}
