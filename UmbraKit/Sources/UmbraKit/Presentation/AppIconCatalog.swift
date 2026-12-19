import Foundation

/// One Home Screen icon you can pick in Settings.
public struct AppIconOption: Identifiable, Equatable, Sendable {
    /// Stable key, also used for the preview image name.
    public let id: String
    public let title: String
    /// Name of the alternate icon set in the asset catalog. `nil` = the main icon.
    public let alternateName: String?

    /// The small picture shown in the picker (an image set, since app icons can't be loaded as images).
    public var previewAsset: String { "IconPreview-\(id)" }
}

/// The icons Umbra ships. The first one is the main icon.
/// Each alternate needs an `<alternateName>.appiconset` in the asset catalog and its name
/// in `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES` (project.yml). Tests check both.
public enum AppIconCatalog {
    public static let all: [AppIconOption] = [
        AppIconOption(id: "ice", title: "Shadow swing · Ice", alternateName: nil),
        AppIconOption(id: "navy", title: "Shadow swing · Navy", alternateName: "AppIcon-Navy"),
        AppIconOption(id: "solidv", title: "Twin blades · Solid V", alternateName: "AppIcon-SolidV"),
        AppIconOption(id: "spark", title: "Twin blades · Blue spark", alternateName: "AppIcon-Spark"),
    ]

    /// The option for what iOS reports as the current alternate icon (unknown names fall back to the main icon).
    public static func option(forAlternateName name: String?) -> AppIconOption {
        all.first { $0.alternateName == name } ?? all[0]
    }
}
