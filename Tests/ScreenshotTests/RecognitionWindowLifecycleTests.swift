import AppKit
import PanelumiKit
import XCTest
@testable import PanelumiCore

/// The recognition window is built once and reused. These tests cover the
/// other half: closing it releases the controller's reference, so the next
/// capture builds a new window instead of showing the closed one again.
///
/// They assert the rebuild, not the deallocation: a test host's NSApplication
/// is not a launched app, and it keeps every window alive for the life of the
/// process. A real app bundle drops the window and its window-server entry
/// when the last reference goes.
final class RecognitionWindowLifecycleTests: XCTestCase {
    private let originKey = "TextRecognitionWindowOrigin"

    @MainActor
    func testClosingReleasesThePanelAndTheNextShowRebuildsIt() async throws {
        try await withRestoredOrigin {
            let controller = TextRecognitionWindowController()

            let closed = try show(controller)
            let screen = try XCTUnwrap(closed.screen)
            closed.setFrameTopLeftPoint(
                NSPoint(x: screen.visibleFrame.minX + 20, y: screen.visibleFrame.maxY - 40)
            )
            let topLeft = NSPoint(x: closed.frame.minX, y: closed.frame.maxY)
            closed.close()

            await drainMainQueue()

            let rebuilt = try show(controller)
            defer { rebuilt.close() }
            XCTAssertFalse(rebuilt === closed, "a closed panel must not be shown again")
            XCTAssertTrue(rebuilt.isVisible)
            XCTAssertEqual(rebuilt.frame.minX, topLeft.x, accuracy: 1)
            XCTAssertEqual(rebuilt.frame.maxY, topLeft.y, accuracy: 1)
        }
    }

    @MainActor
    func testShowingAgainBeforeCleanupKeepsThePanel() async throws {
        try await withRestoredOrigin {
            let controller = TextRecognitionWindowController()
            let first = try show(controller)
            first.close()

            // The release is deferred to the next turn of the main queue.
            let again = try show(controller)
            XCTAssertTrue(again === first, "the panel is reused until the deferred release runs")

            await drainMainQueue()
            XCTAssertTrue(again.isVisible, "the deferred release must not drop a panel shown again")

            let later = try show(controller)
            defer { later.close() }
            XCTAssertTrue(later === again)
        }
    }

    @MainActor
    private func show(
        _ controller: TextRecognitionWindowController,
        text: String = "recognized text"
    ) throws -> RecognitionPanel {
        _ = NSApplication.shared
        controller.show(
            image: NSImage(size: NSSize(width: 40, height: 40)),
            result: TextRecognizer.Result(lines: [text], codes: [])
        )
        return try XCTUnwrap(
            NSApp.windows.compactMap { $0 as? RecognitionPanel }.first {
                $0.isVisible && ($0.delegate as? TextRecognitionWindowController) === controller
            },
            "no visible recognition panel for this controller"
        )
    }

    @MainActor
    private func drainMainQueue() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.main.async { continuation.resume() }
        }
    }

    /// Removes the stored window position for the test and puts it back after.
    @MainActor
    private func withRestoredOrigin(_ body: () async throws -> Void) async rethrows {
        let saved = UserDefaults.standard.object(forKey: originKey)
        UserDefaults.standard.removeObject(forKey: originKey)
        defer {
            if let saved {
                UserDefaults.standard.set(saved, forKey: originKey)
            } else {
                UserDefaults.standard.removeObject(forKey: originKey)
            }
        }
        try await body()
    }
}
