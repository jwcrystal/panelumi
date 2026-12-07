import AppKit
import XCTest
@testable import PanelumiCore

/// The app has one assembly path: `LaunchOptions` → `PanelumiLauncher` →
/// `AppDelegate` → `ScreenshotCoordinator` → `SelectionController`. This test
/// pins both hooks that path carries, so dropping one on the way cannot pass.
final class LaunchInjectionTests: XCTestCase {
    @MainActor
    func testLaunchOptionsCarryBothHooksToTheOverlay() async throws {
        guard !NSScreen.screens.isEmpty else { throw XCTSkip("Needs a screen to host the overlay") }
        _ = NSApplication.shared

        let tint = NSColor(srgbRed: 0.15, green: 0.65, blue: 0.45, alpha: 1)
        var appearanceCalls = 0
        let receiver = LaunchReceiver()
        let options = LaunchOptions(
            selectionAppearance: {
                appearanceCalls += 1
                return SelectionAppearance(tint: tint)
            },
            captureHandoffProvider: receiver
        )

        let coordinator = PanelumiLauncher.makeDelegate(options).screenshotForDebug
        coordinator.screenRecordingGranted = { true }
        coordinator.errorPresentationHook = { XCTFail("Unexpected capture error: \($0)") }
        let controller = coordinator.selectionsForDebug

        controller.begin(
            onCapture: { _, _ in XCTFail("Editing must not deliver a capture") },
            onCancel: {},
            captureBase: { _, _ in nil },
            captureWindows: { _, _, _ in nil }
        )
        defer { controller.abort() }

        let view = try XCTUnwrap(controller.keyTarget())
        XCTAssertEqual(appearanceCalls, 1)
        view.presetSelection(CGRect(x: 20, y: 20, width: 120, height: 80))

        let applied = try XCTUnwrap(view.selectionAppearance.color(for: .editorOutline).usingColorSpace(.sRGB))
        let expected = try XCTUnwrap(tint.usingColorSpace(.sRGB)).withAlphaComponent(0.9)
        assertComponents(of: applied, equal: expected)

        XCTAssertEqual(controller.session.captureHandoffButton?.title, "Open workspace")
        XCTAssertEqual(controller.session.captureHandoffButton?.systemImage, "arrow.up.forward")
        XCTAssertEqual(controller.session.captureHandoffProvider?.identifier, receiver.identifier)

        let screen = try XCTUnwrap(NSScreen.screens.first)
        await coordinator.finish(
            CapturePayload(
                rect: CGRect(x: 20, y: 20, width: 120, height: 80),
                screen: screen,
                annotations: [],
                base: TestFrames.frame(offset: 0),
                watermark: nil,
                watermarkVisible: false
            ),
            .handoff
        )
        XCTAssertEqual(receiver.received.count, 1, "The coordinator kept the receiver the launcher handed it")
    }

    private func assertComponents(of actual: NSColor, equal expected: NSColor, line: UInt = #line) {
        for (a, e) in [(actual.redComponent, expected.redComponent),
                       (actual.greenComponent, expected.greenComponent),
                       (actual.blueComponent, expected.blueComponent),
                       (actual.alphaComponent, expected.alphaComponent)] {
            XCTAssertEqual(a, e, accuracy: 0.005, line: line)
        }
    }
}

@MainActor
private final class LaunchReceiver: CaptureHandoffProvider {
    nonisolated let identifier = "test.launch"
    var button: CaptureHandoffButton? {
        CaptureHandoffButton(title: "Open workspace", systemImage: "arrow.up.forward")
    }
    var received: [CaptureHandoff] = []

    func receive(_ handoff: CaptureHandoff) {
        received.append(handoff)
    }
}
