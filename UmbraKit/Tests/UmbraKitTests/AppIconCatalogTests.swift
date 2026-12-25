import XCTest
@testable import UmbraKit

final class AppIconCatalogTests: XCTestCase {
    func testMainIconComesFirstAndIsTheOnlyOne() {
        XCTAssertNil(AppIconCatalog.all.first?.alternateName)
        XCTAssertEqual(AppIconCatalog.all.filter { $0.alternateName == nil }.count, 1)
    }

    func testIdsAndAlternateNamesAreUnique() {
        let ids = AppIconCatalog.all.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        let names = AppIconCatalog.all.compactMap(\.alternateName)
        XCTAssertEqual(Set(names).count, names.count)
        XCTAssertTrue(names.allSatisfy { $0.hasPrefix("AppIcon-") })
    }

    func testNavyIsTheMainIconAlsoForPhonesThatPickedItBefore() {
        XCTAssertEqual(AppIconCatalog.option(forAlternateName: nil).id, "navy")
        XCTAssertEqual(AppIconCatalog.option(forAlternateName: "AppIcon-Navy").id, "navy")
        XCTAssertEqual(AppIconCatalog.option(forAlternateName: "AppIcon-Ice").id, "ice")
    }

    func testAThemeBringsItsIcon() {
        let ice = AppIconCatalog.option(forAlternateName: "AppIcon-Ice")
        func icon(_ theme: AppTheme, wearing current: AppIconOption) -> String { AppIconCatalog.option(for: theme, current: current).id }
        XCTAssertEqual(icon(.umbra, wearing: ice), "ice", "One that suits stays")
        XCTAssertEqual(icon(.sakura, wearing: ice), "sakura")
        XCTAssertEqual(icon(.matcha, wearing: ice), "matcha")
        XCTAssertEqual(icon(.eclipse, wearing: ice), "silver")
        XCTAssertEqual(icon(.pearl, wearing: ice), "pearl")
        XCTAssertEqual(icon(.umbra, wearing: AppIconCatalog.option(forAlternateName: "AppIcon-Pearl")), "navy")
    }

    func testIconsOfYourThemeComeFirstAndNoneIsLost() {
        XCTAssertEqual(AppIconCatalog.sorted(for: .eclipse).prefix(2).map(\.id), ["silver", "eclipse"])
        for theme in AppTheme.allCases {
            XCTAssertEqual(AppIconCatalog.sorted(for: theme).count, AppIconCatalog.all.count)
            XCTAssertEqual(AppIconCatalog.sorted(for: theme).first?.theme, theme)
        }
        XCTAssertEqual(AppIconCatalog.sorted(for: nil), AppIconCatalog.all, "A theme you made: the normal order")
    }

    /// Every option has its icon set, its preview image, its logo and its entry in project.yml.
    func testAssetsAndBuildSettingsExist() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let assets = root.appendingPathComponent("Umbra/Resources/Assets.xcassets")
        let project = try String(contentsOf: root.appendingPathComponent("project.yml"), encoding: .utf8)
        let fm = FileManager.default
        for option in AppIconCatalog.all {
            let set = option.alternateName ?? "AppIcon"
            XCTAssertTrue(fm.fileExists(atPath: assets.appendingPathComponent("\(set).appiconset/Contents.json").path), set)
            XCTAssertTrue(fm.fileExists(atPath: assets.appendingPathComponent("\(option.previewAsset).imageset/Contents.json").path), option.previewAsset)
            XCTAssertTrue(fm.fileExists(atPath: assets.appendingPathComponent("\(option.logoAsset).imageset/Contents.json").path), option.logoAsset)
            if let name = option.alternateName {
                XCTAssertTrue(project.contains(name), "\(name) missing from project.yml")
            }
        }
    }
}
