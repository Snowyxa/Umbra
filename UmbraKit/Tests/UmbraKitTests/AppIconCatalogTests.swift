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

    func testLooksUpTheCurrentIcon() {
        XCTAssertEqual(AppIconCatalog.option(forAlternateName: nil).id, "ice")
        XCTAssertEqual(AppIconCatalog.option(forAlternateName: "AppIcon-Navy").id, "navy")
        XCTAssertEqual(AppIconCatalog.option(forAlternateName: "Gone").id, "ice")
    }

    /// Every option has its icon set, its preview image and its entry in project.yml.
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
            if let name = option.alternateName {
                XCTAssertTrue(project.contains(name), "\(name) missing from project.yml")
            }
        }
    }
}
