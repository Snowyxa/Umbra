import XCTest
@testable import UmbraKit

final class AppThemeTests: XCTestCase {
    func testUmbraIsTheDefaultAndThereAreFourMore() {
        XCTAssertEqual(AppTheme.allCases.first, .umbra)
        XCTAssertEqual(AppTheme.allCases.count, 5)
        XCTAssertEqual(AppSettings().theme, .umbra)
    }

    func testOriginalLookIsUnchanged() {
        let palette = AppTheme.umbra.palette
        XCTAssertEqual(palette.ink, 0x0B1218)
        XCTAssertEqual(palette.paper, 0xEAF4F8)
        XCTAssertEqual(palette.accent, 0x7FE0FF)
        XCTAssertEqual(palette.panel, 0x000000)
    }

    func testTextReadsInEveryTheme() {
        for theme in AppTheme.allCases {
            let p = theme.palette
            for (name, back) in [("ink", p.ink), ("card", p.card), ("cardRaised", p.cardRaised), ("panel", p.panel)] {
                XCTAssertGreaterThan(ThemePalette.contrast(p.paper, back), 7, "\(theme) text on \(name)")
                XCTAssertGreaterThan(ThemePalette.contrast(p.mist, back), 4.5, "\(theme) quiet text on \(name)")
                XCTAssertGreaterThan(ThemePalette.contrast(p.accent, back), 4.5, "\(theme) accent on \(name)")
            }
            // Filled buttons: page colour as text on the accent.
            XCTAssertGreaterThan(ThemePalette.contrast(p.ink, p.accent), 4.5, "\(theme) button text")
        }
    }

    func testRingsAndStagesStandOutInEveryTheme() {
        for theme in AppTheme.allCases {
            let p = theme.palette
            for color in [p.jade, p.connected, p.amber, p.orange, p.crimson, p.moon, p.indigo, p.dots] {
                XCTAssertGreaterThan(ThemePalette.contrast(color, p.ink), 3, "\(theme) \(String(color, radix: 16))")
            }
            let stages = [p.stageAwake, p.stageLight, p.stageREM, p.stageDeep]
            XCTAssertEqual(Set(stages).count, 4, "\(theme): four different stage colours")
            for color in stages {
                XCTAssertGreaterThan(ThemePalette.contrast(color, p.ink), 2.4, "\(theme) stage \(String(color, radix: 16))")
            }
        }
    }

    func testThemeIsSavedAndAnUnknownOneFallsBack() throws {
        var settings = AppSettings()
        settings.theme = .porcelain
        settings.bandName = "Shadow"
        let data = try JSONEncoder().encode(settings)
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: data), settings)

        let newer = #"{"theme":"fromTheFuture","bandName":"Shadow"}"#
        let read = try JSONDecoder().decode(AppSettings.self, from: Data(newer.utf8))
        XCTAssertEqual(read.theme, .umbra)
        XCTAssertEqual(read.bandName, "Shadow", "The other settings survive")
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8)).theme, .umbra)
    }

    func testLogoFollowsTheThemeAndItsPictureExists() {
        XCTAssertEqual(AppTheme.umbra.logoAsset(appIconID: "navy"), "LogoMark-navy")
        XCTAssertEqual(AppTheme.umbra.logoAsset(), "LogoMark")
        XCTAssertEqual(AppTheme.sakura.logoAsset(appIconID: "navy"), "LogoMark-theme-sakura")
        let assets = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Umbra/Resources/Assets.xcassets")
        for theme in AppTheme.allCases {
            let file = assets.appendingPathComponent("\(theme.logoAsset()).imageset/Contents.json")
            XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), theme.logoAsset())
        }
    }
}
