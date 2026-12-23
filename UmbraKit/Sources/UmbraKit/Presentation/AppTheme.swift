import Foundation

/// The looks you can pick in Settings → Appearance. The first one is Umbra's own.
/// A new theme = one case here plus its palette and its `LogoMark-theme-<id>` (design/brand.py). The tests check
/// that everything stays readable.
public enum AppTheme: String, Codable, CaseIterable, Identifiable, Sendable {
    case umbra
    case sakura
    case matcha
    case eclipse
    case porcelain

    public var id: String { rawValue }

    public var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    public var detail: String {
        switch self {
        case .umbra: return "Blue-black and ice blue. The original."
        case .sakura: return "Dark plum with cherry blossom."
        case .matcha: return "Deep forest with fresh green tea."
        case .eclipse: return "Pure black with a rim of pale gold."
        case .porcelain: return "Light: warm white with cobalt blue."
        }
    }

    /// The see-through logo. Umbra's own look keeps following the app icon you picked.
    public func logoAsset(appIconID: String? = nil) -> String {
        guard self == .umbra else { return "LogoMark-theme-\(rawValue)" }
        return appIconID.map { "LogoMark-\($0)" } ?? "LogoMark"
    }

    public var palette: ThemePalette {
        switch self {
        case .umbra:
            // Taken from the app icon (the blade, Ice).
            return ThemePalette(
                isLight: false,
                ink: 0x0B1218, card: 0x0F171D, cardRaised: 0x17222A, hairline: 0x1C2830, panel: 0x000000,
                paper: 0xEAF4F8, mist: 0x8A9BA4, accent: 0x7FE0FF, dots: 0xFFFFFF,
                jade: 0x5FB49C, connected: 0x3DDC84, amber: 0xE2B04A, orange: 0xE8893A, crimson: 0xD64B5A,
                moon: 0x8CB8E0, indigo: 0x6F8FE8,
                stageAwake: 0xD9DDE2, stageLight: 0xB3A6F5, stageREM: 0xA35BE8, stageDeep: 0xEE8FE0)
        case .sakura:
            return ThemePalette(
                isLight: false,
                ink: 0x160D14, card: 0x1D131B, cardRaised: 0x2B1D28, hairline: 0x362532, panel: 0x0A0509,
                paper: 0xFBEFF4, mist: 0xAE96A3, accent: 0xFF9EBB, dots: 0xFFE9F0,
                jade: 0x7DBFA0, connected: 0x5FDC9A, amber: 0xEBC067, orange: 0xF0956A, crimson: 0xE24A62,
                moon: 0xA9B8EE, indigo: 0xC27FD0,
                stageAwake: 0xF1E3E9, stageLight: 0xB7B0F0, stageREM: 0x8F63D8, stageDeep: 0xFF8FB8)
        case .matcha:
            return ThemePalette(
                isLight: false,
                ink: 0x0B1410, card: 0x101B16, cardRaised: 0x1A2A22, hairline: 0x21342A, panel: 0x050A08,
                paper: 0xF0F5E9, mist: 0x91A598, accent: 0xB9E08C, dots: 0xF0F5E9,
                jade: 0x58B78C, connected: 0x4FDC7E, amber: 0xE3BE55, orange: 0xE8935A, crimson: 0xDB5F5C,
                moon: 0x9CCBDC, indigo: 0x6F9FD8,
                stageAwake: 0xE4EADF, stageLight: 0x9AD1C2, stageREM: 0x468F87, stageDeep: 0xC9E077)
        case .eclipse:
            return ThemePalette(
                isLight: false,
                ink: 0x000000, card: 0x0C0B0A, cardRaised: 0x1A1816, hairline: 0x28251F, panel: 0x100E0B,
                paper: 0xF6F1E7, mist: 0x9C958A, accent: 0xE6D0A0, dots: 0xF6F1E7,
                jade: 0x7FB894, connected: 0x5BD68C, amber: 0xE3A93C, orange: 0xE28545, crimson: 0xCF5059,
                moon: 0xA9BFD6, indigo: 0x9A9FD4,
                stageAwake: 0xEDE8DE, stageLight: 0xAEBBD2, stageREM: 0x6F7AB4, stageDeep: 0xDCC089)
        case .porcelain:
            // The one light theme. Every colour is darker here, so it reads on white.
            return ThemePalette(
                isLight: true,
                ink: 0xF7F5F0, card: 0xFFFFFF, cardRaised: 0xEAE8E2, hairline: 0xDAD8D1, panel: 0xE2E7F2,
                paper: 0x16213A, mist: 0x596377, accent: 0x1F4FC4, dots: 0x16213A,
                jade: 0x2A7D61, connected: 0x147A43, amber: 0x966408, orange: 0xB4530F, crimson: 0xC02F45,
                moon: 0x3A79B8, indigo: 0x5B58C8,
                stageAwake: 0x8A93A5, stageLight: 0x6FA0E0, stageREM: 0x7A5FD0, stageDeep: 0x1B3A8A)
        }
    }
}

/// Every colour of a theme as 0xRRGGBB. Same names as the app's `Theme`.
public struct ThemePalette: Equatable, Sendable {
    public let isLight: Bool
    /// Page background, cards, raised cards, thin lines.
    public let ink, card, cardRaised, hairline: UInt32
    /// Bars that stand out from the page, like the sync box (black in the original).
    public let panel: UInt32
    /// Main text, quiet text, the one accent.
    public let paper, mist, accent: UInt32
    /// The dots that draw the band.
    public let dots: UInt32
    /// These keep their meaning in every theme: good, connected, medium, busy, low.
    public let jade, connected, amber, orange, crimson: UInt32
    /// Sleep and strain.
    public let moon, indigo: UInt32
    public let stageAwake, stageLight, stageREM, stageDeep: UInt32

    /// How well two colours read on each other: 1 (invisible) to 21 (black on white). WCAG 2.
    public static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    private static func luminance(_ hex: UInt32) -> Double {
        func channel(_ shift: UInt32) -> Double {
            let value = Double((hex >> shift) & 0xFF) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        let red = 0.2126 * channel(16), green = 0.7152 * channel(8), blue = 0.0722 * channel(0)
        return red + green + blue
    }
}
