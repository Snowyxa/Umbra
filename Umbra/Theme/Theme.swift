import SwiftUI
import UIKit
import UmbraKit

/// The colours of the theme you picked (the values live in `AppTheme` and `CustomTheme` in UmbraKit).
final class ThemeColors {
    let look: ThemeLook
    let isLight: Bool
    let ink, card, cardRaised, hairline, panel, paper, mist, accent, dots: Color
    let jade, connected, amber, orange, crimson, moon, indigo: Color
    let stageAwake, stageLight, stageREM, stageDeep: Color

    init(_ look: ThemeLook) {
        let p = look.palette
        self.look = look
        isLight = p.isLight
        ink = Color(hex: p.ink)
        card = Color(hex: p.card)
        cardRaised = Color(hex: p.cardRaised)
        hairline = Color(hex: p.hairline)
        panel = Color(hex: p.panel)
        paper = Color(hex: p.paper)
        mist = Color(hex: p.mist)
        accent = Color(hex: p.accent)
        dots = Color(hex: p.dots)
        jade = Color(hex: p.jade)
        connected = Color(hex: p.connected)
        amber = Color(hex: p.amber)
        orange = Color(hex: p.orange)
        crimson = Color(hex: p.crimson)
        moon = Color(hex: p.moon)
        indigo = Color(hex: p.indigo)
        stageAwake = Color(hex: p.stageAwake)
        stageLight = Color(hex: p.stageLight)
        stageREM = Color(hex: p.stageREM)
        stageDeep = Color(hex: p.stageDeep)
    }

    /// The logo for a theme you made: the silver blade, tinted with your accent.
    private(set) lazy var tintedLogo: UIImage = {
        guard let silver = UIImage(named: "LogoMark-silver") else { return UIImage() }
        let box = CGRect(origin: .zero, size: silver.size)
        return UIGraphicsImageRenderer(size: silver.size).image { context in
            silver.draw(in: box)
            UIColor(accent).setFill()
            context.fill(box, blendMode: .multiply)
            // Multiply also paints the empty part; keep only the blade.
            silver.draw(in: box, blendMode: .destinationIn, alpha: 1)
        }
    }()
}

/// Holds the current theme. Because it's observable, every view that reads a `Theme` colour while it
/// draws itself updates by itself when you pick another one: no restart, and you keep your place.
@Observable
final class ThemeStore {
    static let shared = ThemeStore()
    private(set) var colors = ThemeColors(ThemeLook(.umbra))

    /// At startup, before iOS has any window to colour (`applyToWindows` follows once there is one).
    func load(_ look: ThemeLook) {
        if look != colors.look { colors = ThemeColors(look) }
    }

    /// You picked another one.
    @MainActor
    func select(_ look: ThemeLook) {
        load(look)
        applyToWindows()
    }

    /// The parts iOS draws itself (menus, alerts, wheels, the keyboard, the status bar) follow the window.
    @MainActor
    func applyToWindows() {
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows {
                window.overrideUserInterfaceStyle = colors.isLight ? .light : .dark
                window.tintColor = UIColor(colors.accent)
            }
        }
    }
}

/// Umbra's look. Always use these names, never a fixed colour, so a view matches every theme.
/// Recovery keeps the familiar green / yellow / red meaning in all of them.
enum Theme {
    private static var now: ThemeColors { ThemeStore.shared.colors }

    static var isLight: Bool { now.isLight }
    static var colorScheme: ColorScheme { now.isLight ? .light : .dark }

    /// The page.
    static var ink: Color { now.ink }
    static var card: Color { now.card }
    static var cardRaised: Color { now.cardRaised }
    static var hairline: Color { now.hairline }
    /// Bars that stand out from the page, like the sync box.
    static var panel: Color { now.panel }
    /// Text, and quieter text.
    static var paper: Color { now.paper }
    static var mist: Color { now.mist }
    /// The one accent colour, used sparingly.
    static var accent: Color { now.accent }
    /// Text on a coloured gradient: always the light one of the two.
    static var onColor: Color { now.isLight ? now.ink : now.paper }
    /// The dots that draw the band.
    static var dots: Color { now.dots }
    /// Soft shadow under floating things. Lighter on a light page, where a dark one looks dirty.
    static var shadow: Color { Color.black.opacity(now.isLight ? 0.16 : 0.5) }

    static var jade: Color { now.jade }
    /// Bright green for "band connected" dots, like WHOOP's.
    static var connected: Color { now.connected }
    static var amber: Color { now.amber }
    static var orange: Color { now.orange }
    static var crimson: Color { now.crimson }
    /// Sleep: a soft blue, like WHOOP's sleep colour, so it stands out from the page.
    static var moon: Color { now.moon }
    static var indigo: Color { now.indigo }

    static var stageAwake: Color { now.stageAwake }
    static var stageLight: Color { now.stageLight }
    static var stageREM: Color { now.stageREM }
    static var stageDeep: Color { now.stageDeep }

    /// The see-through logo in the theme's colours. The original look follows the app icon you picked.
    static func logoMark(appIconID: String? = nil) -> UIImage {
        let colors = now
        guard let theme = colors.look.builtIn else { return colors.tintedLogo }
        return UIImage(named: theme.logoAsset(appIconID: appIconID)) ?? UIImage()
    }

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

extension Color {
    /// 0xRRGGBB, for saving a colour you picked. Colours outside the normal range are pulled back in.
    var hex: UInt32 {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(self).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        func byte(_ value: CGFloat) -> UInt32 { UInt32((min(1, max(0, value)) * 255).rounded()) }
        return byte(red) << 16 | byte(green) << 8 | byte(blue)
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
