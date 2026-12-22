import XCTest
@testable import RecipeKit

final class LinkPolicyTests: XCTestCase {
    private func safe(_ text: String) -> String? { URL(string: text).flatMap(LinkPolicy.safe)?.absoluteString }

    func testNormalPagesAreFineAndAlwaysEncrypted() {
        XCTAssertEqual(safe("https://www.instagram.com/p/abc/"), "https://www.instagram.com/p/abc/")
        XCTAssertEqual(safe("http://dagelijksekost.een.be/gerechten"), "https://dagelijksekost.een.be/gerechten")
    }

    func testHomeNetworkFilesAndOddSchemesAreRefused() {
        for bad in ["http://192.168.1.1/admin", "https://127.0.0.1/", "https://localhost/x", "https://router.local/", "https://nas.home/",
                    "https://[::1]/", "https://2130706433/", "https://0x7f.1/", "https://10.0.0.1:8080/", "file:///etc/passwd",
                    "javascript:alert(1)", "tel:112", "https://user:pw@example.com/", "https://example.com:8443/"] {
            XCTAssertNil(safe(bad), bad)
        }
    }

    func testOnlyRealPicturesCount() {
        XCTAssertTrue(LinkPolicy.isImage(Data([0xFF, 0xD8, 0xFF, 0xE0] + [UInt8](repeating: 0, count: 20))))
        XCTAssertFalse(LinkPolicy.isImage(Data("<html><body>login</body></html>".utf8)))
        XCTAssertFalse(LinkPolicy.isImage(Data([0xFF])))
    }

    /// A post code with strange characters used to be force-unwrapped into an address: that could close the app,
    /// and again at every launch while the link waited in the inbox.
    func testStrangePostCodesNeverCrash() {
        for code in ["%00", "%5B%5D", "a%20b", "%F0%9F%8D%95", "..", "%2F%2F", "\\", "<x>"] {
            for site in ["instagram.com/reel/", "instagram.com/p/", "tiktok.com/@x/video/", "youtu.be/", "youtube.com/shorts/"] {
                _ = LinkResolver.resolve("https://www." + site + code)?.embedURL
            }
        }
        XCTAssertEqual(LinkResolver.resolve("https://www.instagram.com/reel/C1a_b-9/?igsh=x")?.id, "C1a_b-9")
    }
}
