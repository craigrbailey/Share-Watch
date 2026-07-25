import XCTest
@testable import ShareWatch

final class ShareURLTests: XCTestCase {
    func testSanitizesSMBURLAndRemovesPassword() throws {
        let url = try ShareURL.sanitized(
            from: "smb://Craig:secret@TOWER.local/plex-media/?token=bad#fragment"
        )
        let components = try XCTUnwrap(
            URLComponents(url: url, resolvingAgainstBaseURL: false)
        )

        XCTAssertEqual(components.scheme, "smb")
        XCTAssertEqual(components.host, "tower.local")
        XCTAssertEqual(components.user, "Craig")
        XCTAssertNil(components.password)
        XCTAssertNil(components.query)
        XCTAssertNil(components.fragment)
        XCTAssertEqual(components.path, "/plex-media")
    }

    func testRequiresSMBSchemeHostAndShare() {
        XCTAssertThrowsError(try ShareURL.sanitized(from: "https://tower/plex"))
        XCTAssertThrowsError(try ShareURL.sanitized(from: "smb:///plex"))
        XCTAssertThrowsError(try ShareURL.sanitized(from: "smb://tower"))
    }

    func testIdentityIgnoresUsernameAndCase() throws {
        let first = try ShareURL.sanitized(from: "smb://Craig@TOWER.local/Plex-Media")
        let second = try ShareURL.sanitized(from: "smb://tower.local/plex-media")
        XCTAssertEqual(ShareURL.identity(for: first), ShareURL.identity(for: second))
    }

    func testShortNameCapsMenuLabelAtThirtyCharacters() {
        let value = String(repeating: "a", count: 45)
        XCTAssertEqual(ShareURL.shortName(value).count, 30)
        XCTAssertTrue(ShareURL.shortName(value).hasSuffix("..."))
    }
}

