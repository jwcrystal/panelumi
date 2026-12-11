import XCTest
@testable import PanelumiKit

final class UpdateStateTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var state: UpdateState!

    private let now = Date()
    private let release = ReleaseInfo(
        version: "0.9.0",
        url: URL(string: "https://github.com/jwcrystal/panelumi/releases/tag/v0.9.0")!
    )

    override func setUp() {
        super.setUp()
        suiteName = "UpdateStateTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        state = UpdateState(defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        state = nil
        suiteName = nil
        super.tearDown()
    }

    // MARK: - Throttle
    func testFreshStateIsDue() {
        XCTAssertTrue(state.isCheckDue(now: now))
    }

    func testCheckIsNotDueWithinTheInterval() {
        state.record(.upToDate, at: now)
        XCTAssertFalse(state.isCheckDue(now: now.addingTimeInterval(60 * 60)))
        XCTAssertFalse(state.isCheckDue(now: now.addingTimeInterval(UpdateState.checkInterval - 1)))
    }

    func testCheckIsDueOnceTheIntervalPassed() {
        state.record(.upToDate, at: now)
        XCTAssertTrue(state.isCheckDue(now: now.addingTimeInterval(UpdateState.checkInterval)))
    }

    func testFailedAttemptCountsAgainstTheInterval() {
        state.recordFailure(at: now)
        XCTAssertFalse(state.isCheckDue(now: now.addingTimeInterval(60 * 60)))
        XCTAssertTrue(state.isCheckDue(now: now.addingTimeInterval(UpdateState.checkInterval)))
    }

    func testAttemptRecordedBeforeTheRequestAlreadyThrottles() {
        state.recordAttempt(at: now)
        XCTAssertFalse(state.isCheckDue(now: now.addingTimeInterval(1)))
    }

    // MARK: - Cached release
    func testAvailableReleaseShowsUntilTheVersionCatchesUp() {
        state.record(.updateAvailable(release), at: now)
        XCTAssertEqual(state.availableRelease(currentVersion: "0.8.0"), release)
        XCTAssertNil(state.availableRelease(currentVersion: "0.9.0"))
        XCTAssertNil(state.availableRelease(currentVersion: "0.10.0"))
    }

    func testUpToDateClearsTheCachedRelease() {
        state.record(.updateAvailable(release), at: now)
        state.record(.upToDate, at: now)
        XCTAssertNil(state.availableRelease(currentVersion: "0.8.0"))
    }

    func testNothingCachedMeansNoRelease() {
        XCTAssertNil(state.availableRelease(currentVersion: "0.8.0"))
    }
}