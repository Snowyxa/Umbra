import Foundation

/// A theme you made yourself. You pick four colours; Umbra works out the other sixteen, so every
/// page matches and stays readable whatever you choose.
public struct CustomTheme: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    /// 0xRRGGBB.
    public var background, accent, sleep, strain: UInt32

    public init(id: String = UUID().uuidString, name: String = "", background: UInt32, accent: UInt32, sleep: UInt32, strain: UInt32) {
        self.id = id
        self.name = name
        self.background = background
        self.accent = accent
        self.sleep = sleep
        self.strain = strain
    }

    /// A new one starts as a copy of the look you have now.
    public init(from palette: ThemePalette) {
        self.init(background: palette.ink, accent: palette.accent, sleep: palette.moon, strain: palette.indigo)
    }

    /// The name as shown. Empty becomes "My theme".
    public var title: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "My theme" : String(trimmed.prefix(16))
    }

    public var palette: ThemePalette {
        let isLight = ThemePalette.luminance(background) > 0.35
        let text: UInt32 = isLight ? 0x000000 : 0xFFFFFF
        let far: UInt32 = isLight ? 0xFFFFFF : 0x000000

        // A middle grey can't carry dark or light text well: move it lighter or darker until it can.
        let ink = Self.move(background, towards: far) { ThemePalette.contrast(text, Self.mix($0, text, 0.10)) >= 9 }
        let raised = Self.mix(ink, text, 0.10)
        let card = isLight ? Self.mix(ink, far, 0.40) : Self.mix(ink, text, 0.035)
        let panel = isLight ? Self.mix(ink, text, 0.07) : Self.mix(ink, far, 0.60)
        let backs = [ink, card, raised, panel]
        func readable(_ color: UInt32, _ minimum: Double, on backs: [UInt32]) -> UInt32 {
            Self.move(color, towards: text) { color in backs.allSatisfy { ThemePalette.contrast(color, $0) >= minimum } }
        }

        let paper = readable(Self.mix(text, accent, 0.08), 7.1, on: backs)
        let mist = readable(Self.mix(paper, ink, 0.45), 4.6, on: backs)
        let accentColor = readable(accent, 4.6, on: backs)
        let moon = readable(sleep, 3.1, on: backs)
        let indigo = readable(strain, 3.1, on: backs)
        // Good, medium and low keep their green, yellow and red.
        let base = (isLight ? AppTheme.pearl : AppTheme.umbra).palette
        return ThemePalette(
            isLight: isLight,
            ink: ink, card: card, cardRaised: raised, hairline: Self.mix(ink, text, 0.15), panel: panel,
            paper: paper, mist: mist, accent: accentColor, dots: paper,
            jade: readable(base.jade, 3.1, on: backs), connected: readable(base.connected, 3.1, on: backs),
            amber: readable(base.amber, 3.1, on: backs), orange: readable(base.orange, 3.1, on: backs),
            crimson: readable(base.crimson, 3.1, on: backs),
            moon: moon, indigo: indigo,
            stageAwake: Self.mix(paper, mist, 0.35), stageLight: Self.mix(moon, paper, 0.30),
            stageREM: readable(Self.mix(indigo, ink, 0.20), 2.5, on: backs), stageDeep: accentColor)
    }

    /// `amount` 0 = all `a`, 1 = all `b`.
    static func mix(_ a: UInt32, _ b: UInt32, _ amount: Double) -> UInt32 {
        func channel(_ shift: UInt32) -> UInt32 {
            let from = Double((a >> shift) & 0xFF), to = Double((b >> shift) & 0xFF)
            return UInt32((from + (to - from) * amount).rounded()) << shift
        }
        return channel(16) | channel(8) | channel(0)
    }

    /// Moves a colour in small steps, and only as far as needed.
    private static func move(_ color: UInt32, towards target: UInt32, until isGood: (UInt32) -> Bool) -> UInt32 {
        for step in 0...50 {
            let moved = mix(color, target, Double(step) / 50)
            if isGood(moved) { return moved }
        }
        return target
    }
}

/// The look the app has right now: one of Umbra's own, or one you made.
public struct ThemeLook: Equatable, Sendable {
    public let id: String
    public let title: String
    public let palette: ThemePalette
    /// Umbra's own theme behind it. `nil` = made by you (the logo then takes your accent colour).
    public let builtIn: AppTheme?

    public init(_ theme: AppTheme) {
        id = theme.id
        title = theme.title
        palette = theme.palette
        builtIn = theme
    }

    public init(_ theme: CustomTheme) {
        id = theme.id
        title = theme.title
        palette = theme.palette
        builtIn = nil
    }
}

extension AppSettings {
    public var look: ThemeLook {
        if let mine = customThemes.first(where: { $0.id == customThemeID }) { return ThemeLook(mine) }
        return ThemeLook(theme)
    }

    public mutating func choose(_ theme: AppTheme) {
        self.theme = theme
        customThemeID = nil
    }

    /// Adds your theme, or replaces the older version of it, and puts it on.
    public mutating func save(_ mine: CustomTheme) {
        if let index = customThemes.firstIndex(where: { $0.id == mine.id }) {
            customThemes[index] = mine
        } else {
            customThemes.append(mine)
        }
        customThemeID = mine.id
    }

    /// If you were wearing it, the last of Umbra's own themes comes back.
    public mutating func deleteTheme(id: String) {
        customThemes.removeAll { $0.id == id }
        if customThemeID == id { customThemeID = nil }
    }
}
