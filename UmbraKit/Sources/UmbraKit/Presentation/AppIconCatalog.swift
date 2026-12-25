import Foundation

/// One Home Screen icon you can pick in Settings → Appearance.
public struct AppIconOption: Identifiable, Equatable, Sendable {
    /// Stable key, also used for the preview image name.
    public let id: String
    public let title: String
    /// Name of the alternate icon set in the asset catalog. `nil` = the main icon.
    public let alternateName: String?
    /// The theme it goes with. Picking that theme puts one of its icons on.
    public let theme: AppTheme

    /// The small picture shown in the picker (an image set, since app icons can't be loaded as images).
    public var previewAsset: String { "IconPreview-\(id)" }
    /// The see-through logo in this icon's colours, for inside the app.
    public var logoAsset: String { "LogoMark-\(id)" }
}

/// The icons Umbra ships: the blade logo in eight colours. The first one is the main icon, and the first one of a
/// theme is the one that theme puts on.
/// Each alternate needs an `<alternateName>.appiconset` in the asset catalog and its name
/// in `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES` (project.yml). Tests check both.
public enum AppIconCatalog {
    public static let all: [AppIconOption] = [
        AppIconOption(id: "navy", title: "Navy", alternateName: nil, theme: .umbra),
        AppIconOption(id: "ice", title: "Ice", alternateName: "AppIcon-Ice", theme: .umbra),
        AppIconOption(id: "original", title: "Original", alternateName: "AppIcon-Original", theme: .umbra),
        AppIconOption(id: "sakura", title: "Sakura", alternateName: "AppIcon-Sakura", theme: .sakura),
        AppIconOption(id: "matcha", title: "Matcha", alternateName: "AppIcon-Matcha", theme: .matcha),
        AppIconOption(id: "silver", title: "Silver", alternateName: "AppIcon-Silver", theme: .eclipse),
        AppIconOption(id: "eclipse", title: "Gold", alternateName: "AppIcon-Eclipse", theme: .eclipse),
        AppIconOption(id: "pearl", title: "Pearl", alternateName: "AppIcon-Pearl", theme: .pearl),
    ]

    /// The option for what iOS reports as the current alternate icon (unknown names fall back to the main icon).
    /// "AppIcon-Navy" is such a name: Navy was an extra icon before it became the main one.
    public static func option(forAlternateName name: String?) -> AppIconOption {
        all.first { $0.alternateName == name } ?? all[0]
    }

    /// The icon to wear with a theme: the one you have if it suits, else the theme's first.
    public static func option(for theme: AppTheme, current: AppIconOption) -> AppIconOption {
        current.theme == theme ? current : all.first { $0.theme == theme } ?? all[0]
    }

    /// Every icon, the ones that go with your theme first.
    public static func sorted(for theme: AppTheme?) -> [AppIconOption] {
        all.filter { $0.theme == theme } + all.filter { $0.theme != theme }
    }
}
