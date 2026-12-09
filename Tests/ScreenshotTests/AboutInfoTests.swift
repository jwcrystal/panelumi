import XCTest
@testable import PanelumiCore

final class AboutInfoTests: XCTestCase {
    private let versionOnly: [String: Any] = [
        "CFBundleShortVersionString": "0.15.3",
        "CFBundleVersion": "0.15.3",
    ]

    func testWithoutTheCoreKeyThePaneKeepsItsOwnItems() {
        let about = AboutInfo(info: versionOnly)

        XCTAssertFalse(about.isEmbeddedCore)
        XCTAssertNil(about.coreVersion)
        XCTAssertEqual(about.versionLine, "Version 0.15.3")
        XCTAssertEqual(about.repositoryTitle, "Repository")
        XCTAssertEqual(about.issuesTitle, "Report an Issue")
    }

    func testCoreVersionSharesTheVersionLineAndNamesTheCoreInBothLinks() {
        var info = versionOnly
        info["PanelumiBundledCoreVersion"] = "0.15.3"

        let about = AboutInfo(info: info)

        XCTAssertTrue(about.isEmbeddedCore)
        XCTAssertEqual(about.versionLine, "Version 0.15.3 · Core 0.15.3")
        XCTAssertEqual(about.repositoryTitle, "Core source")
        XCTAssertEqual(about.issuesTitle, "Report a core issue")
    }

    func testCopyrightAppearsOnlyWhenTheKeyHasText() {
        XCTAssertNil(AboutInfo(info: versionOnly).copyright)

        var info = versionOnly
        info["NSHumanReadableCopyright"] = "© 2026 Jared Wang"
        XCTAssertEqual(AboutInfo(info: info).copyright, "© 2026 Jared Wang")
    }

    func testBlankKeysCountAsAbsent() {
        var info = versionOnly
        info["PanelumiBundledCoreVersion"] = "  \n"
        info["NSHumanReadableCopyright"] = ""

        let about = AboutInfo(info: info)

        XCTAssertFalse(about.isEmbeddedCore)
        XCTAssertEqual(about.versionLine, "Version 0.15.3")
        XCTAssertNil(about.copyright)
        XCTAssertEqual(about.repositoryTitle, "Repository")
        XCTAssertEqual(about.issuesTitle, "Report an Issue")
    }

    func testTheBuildVersionStillComesFromTheInfoDictionary() {
        let about = AboutInfo(info: versionOnly)

        XCTAssertEqual(about.build.version, "0.15.3")
    }
}
