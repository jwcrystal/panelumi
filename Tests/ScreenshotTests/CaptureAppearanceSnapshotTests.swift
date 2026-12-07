import AppKit
import XCTest
@testable import PanelumiCore

final class CaptureAppearanceSnapshotTests: XCTestCase {
    func testLaunchOptionsDefaultOmitsAppearanceClosure() {
        XCTAssertNil(LaunchOptions().selectionAppearance)
    }

    @MainActor
    func testSelectionKeepsItsAppearanceThroughEditingAndRefreshesOnNextCapture() throws {
        guard !NSScreen.screens.isEmpty else { throw XCTSkip("Needs a screen to host the overlay") }
        let first = NSColor(srgbRed: 0.25, green: 0.5, blue: 0.75, alpha: 1)
        let second = NSColor(srgbRed: 0.75, green: 0.5, blue: 0.25, alpha: 1)
        var calls = 0
        let options = LaunchOptions(selectionAppearance: {
            calls += 1
            return SelectionAppearance(tint: calls == 1 ? first : second)
        })
        let controller = SelectionController(selectionAppearance: options.selectionAppearance)
        defer { controller.abort() }
        XCTAssertNotEqual(options, LaunchOptions())
        XCTAssertEqual(options, options)
        XCTAssertEqual(calls, 0)

        func begin() {
            controller.begin(
                onCapture: { _, _ in XCTFail("Editing must not deliver a capture") },
                onCancel: {},
                captureBase: { _, _ in nil },
                captureWindows: { _, _, _ in nil }
            )
        }

        begin()
        let firstView = try XCTUnwrap(controller.keyTarget())
        XCTAssertEqual(calls, 1)
        XCTAssertEqual(firstView.selectionAppearance.color(for: .regionOutline), first.withAlphaComponent(0.9))
        XCTAssertEqual(firstView.selectionAppearance.backdropOutlineColor, first.withAlphaComponent(0.9).cgColor)

        firstView.presetSelection(CGRect(x: 20, y: 20, width: 120, height: 80))
        XCTAssertNotNil(firstView.toolbarHost)
        XCTAssertEqual(firstView.selectionAppearance.color(for: .editorOutline), first.withAlphaComponent(0.9))
        XCTAssertEqual(calls, 1)

        controller.abort()
        begin()
        let secondView = try XCTUnwrap(controller.keyTarget())
        XCTAssertEqual(calls, 2)
        XCTAssertEqual(secondView.selectionAppearance.color(for: .regionOutline), second.withAlphaComponent(0.9))
        XCTAssertEqual(firstView.selectionAppearance.color(for: .editorOutline), first.withAlphaComponent(0.9))
    }
}
