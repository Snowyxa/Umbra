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

    func testEveryThemeIsReadable() {
        for theme in AppTheme.allCases {
            check(theme.palette, "\(theme)")
            let p = theme.palette
            XCTAssertEqual(Set([p.stageAwake, p.stageLight, p.stageREM, p.stageDeep]).count, 4, "\(theme): four stage colours")
        }
    }

    /// Whatever you pick, even white on white or a middle grey, your theme stays readable.
    func testEveryThemeYouCanMakeIsReadable() {
        let levels: [UInt32] = [0x00, 0x55, 0xAA, 0xFF]
        var colors: [UInt32] = [0x808080, 0x9A9A9A]
        for red in levels { for green in levels { for blue in levels { colors.append(red << 16 | green << 8 | blue) } } }
        for background in colors {
            for accent in [background, 0x000000, 0xFFFFFF, 0xFF0000, 0x00FF00, 0x0000FF] {
                let mine = CustomTheme(background: background, accent: accent, sleep: accent, strain: background)
                check(mine.palette, String(background, radix: 16) + " + " + String(accent, radix: 16))
            }
        }
    }

    private func check(_ p: ThemePalette, _ name: String) {
        for back in [p.ink, p.card, p.cardRaised, p.panel] {
            XCTAssertGreaterThan(ThemePalette.contrast(p.paper, back), 7, "\(name): text")
            XCTAssertGreaterThan(ThemePalette.contrast(p.mist, back), 4.5, "\(name): quiet text")
            XCTAssertGreaterThan(ThemePalette.contrast(p.accent, back), 4.5, "\(name): accent")
        }
        for color in [p.jade, p.connected, p.amber, p.orange, p.crimson, p.moon, p.indigo, p.dots] {
            XCTAssertGreaterThan(ThemePalette.contrast(color, p.ink), 3, "\(name): \(String(color, radix: 16))")
        }
        for color in [p.stageAwake, p.stageLight, p.stageREM, p.stageDeep] {
            XCTAssertGreaterThan(ThemePalette.contrast(color, p.ink), 2.4, "\(name): stage \(String(color, radix: 16))")
        }
    }

    func testAGoodColourIsKeptAsPicked() {
        let palette = CustomTheme(background: 0x101018, accent: 0xFFB0D0, sleep: 0x90B0F0, strain: 0xC090F0).palette
        XCTAssertEqual(palette.ink, 0x101018)
        XCTAssertEqual(palette.accent, 0xFFB0D0)
        XCTAssertEqual(palette.moon, 0x90B0F0)
        XCTAssertEqual(palette.indigo, 0xC090F0)
        XCTAssertFalse(palette.isLight)
        XCTAssertTrue(CustomTheme(from: AppTheme.pearl.palette).palette.isLight)
    }

    func testMakeEditAndDeleteYourOwn() throws {
        var settings = AppSettings()
        settings.choose(.matcha)
        var mine = CustomTheme(from: settings.look.palette)
        XCTAssertEqual(mine.title, "My theme")
        settings.save(mine)
        XCTAssertEqual(settings.look.id, mine.id)
        XCTAssertNil(settings.look.builtIn)

        mine.name = "  Night sea  "
        settings.save(mine)
        XCTAssertEqual(settings.customThemes.count, 1, "Editing doesn't make a second one")
        XCTAssertEqual(settings.look.title, "Night sea")
        let data = try JSONEncoder().encode(settings)
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: data), settings)

        settings.deleteTheme(id: mine.id)
        XCTAssertTrue(settings.customThemes.isEmpty)
        XCTAssertEqual(settings.look, ThemeLook(.matcha), "Back to the last of Umbra's own")
    }

    func testThemeIsSavedAndAnUnknownOneFallsBack() throws {
        var settings = AppSettings()
        settings.theme = .pearl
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
        XCTAssertEqual(AppTheme.umbra.logoAsset(), "LogoMark-ice")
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
