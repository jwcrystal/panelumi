import XCTest
import PanelumiCore

final class CaptureHandoffAPITests: XCTestCase {
    func testLaunchOptionsDefaultToNoReceiver() {
        XCTAssertNil(LaunchOptions().captureHandoffProvider)
        XCTAssertEqual(LaunchOptions(), LaunchOptions(captureHandoffProvider: nil))
    }

    func testLaunchOptionsCompareStableReceiverIdentity() {
        let first = LaunchOptions(captureHandoffProvider: Receiver(identifier: "test.first"))
        let same = LaunchOptions(captureHandoffProvider: Receiver(identifier: "test.first"))
        let other = LaunchOptions(captureHandoffProvider: Receiver(identifier: "test.other"))
        XCTAssertEqual(first, same)
        XCTAssertNotEqual(first, other)
        XCTAssertNotEqual(first, LaunchOptions())
    }

    @MainActor
    func testButtonDescriptionIsAnUnmodifiedValue() {
        let button = CaptureHandoffButton(title: "Open workspace", systemImage: "arrow.up.forward")
        XCTAssertEqual(button.title, "Open workspace")
        XCTAssertEqual(button.systemImage, "arrow.up.forward")
        XCTAssertEqual(button, CaptureHandoffButton(title: button.title, systemImage: button.systemImage))
        XCTAssertNil(Receiver(identifier: "test.hidden").button)
    }
}

private struct Receiver: CaptureHandoffProvider {
    let identifier: String
    @MainActor var button: CaptureHandoffButton? { nil }
    @MainActor func receive(_ handoff: CaptureHandoff) {}
}
