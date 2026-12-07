import AppKit
import SwiftUI
import UniformTypeIdentifiers
import XCTest
@testable import PanelumiCore

final class CaptureHandoffTests: XCTestCase {
    @MainActor
    func testAbsentAndHiddenButtonsLeaveToolbarOrderAndSizeUnchanged() throws {
        let absent = try Harness()
        defer { absent.cleanup() }
        let bare = try toolbarSnapshot(absent.controller.session)
        absent.cleanup()
        let receiver = HandoffReceiver()
        receiver.button = nil
        let hidden = try Harness(receiver: receiver)
        defer { hidden.cleanup() }
        let withoutButton = try toolbarSnapshot(hidden.controller.session)
        XCTAssertEqual(bare.size, withoutButton.size)
        XCTAssertEqual(bare.pixels, withoutButton.pixels, "Every existing tool and output stays in place")
        hidden.controller.session.onHandoff()
        XCTAssertTrue(hidden.controller.isActive)
        XCTAssertTrue(hidden.outputs.isEmpty)
        XCTAssertTrue(receiver.received.isEmpty)
    }

    @MainActor
    func testButtonIsSnapshottedAtEditingAndAppendedBeforeClose() throws {
        let receiver = HandoffReceiver()
        let harness = try Harness(receiver: receiver)
        defer { harness.cleanup() }
        let original = harness.controller.session.captureHandoffButton
        XCTAssertEqual(receiver.buttonReads, 1)
        receiver.button = nil
        let first = try toolbarSnapshot(harness.controller.session)
        let second = try toolbarSnapshot(harness.controller.session)
        XCTAssertEqual(harness.controller.session.captureHandoffButton, original)
        XCTAssertEqual(receiver.buttonReads, 1, "Rendering must not ask the provider")
        XCTAssertEqual(first.pixels, second.pixels)
        let bare = try toolbarSnapshot(CaptureSession())
        XCTAssertGreaterThan(first.size.width, bare.size.width)
        XCTAssertEqual(first.size.height, bare.size.height)
        harness.controller.session.onHandoff()
        XCTAssertEqual(receiver.buttonReads, 2)
        XCTAssertTrue(harness.controller.isActive, "A withdrawn action leaves the editor open")
        XCTAssertTrue(harness.outputs.isEmpty)
        XCTAssertTrue(receiver.received.isEmpty)
    }

    @MainActor
    func testOrdinaryKeyboardOutputsAndCancellationAreUnchanged() throws {
        for provider in [nil, HandoffReceiver(hidden: true), HandoffReceiver()] {
            for (code, text, output) in [(UInt16(36), "\r", CaptureSession.Output.copy),
                                          (49, " ", .save), (35, "p", .pin)] {
                let harness = try Harness(receiver: provider)
                defer { harness.cleanup() }
                XCTAssertNil(harness.view.handleKeyEvent(key(code, text, in: harness.view)))
                XCTAssertEqual(harness.outputs, [output])
                XCTAssertFalse(harness.controller.isActive)
                XCTAssertTrue(provider?.received.isEmpty ?? true)
            }
            let harness = try Harness(receiver: provider)
            defer { harness.cleanup() }
            XCTAssertNil(harness.view.handleKeyEvent(key(53, "\u{1b}", in: harness.view)))
            XCTAssertEqual(harness.cancellations, 1)
            XCTAssertTrue(harness.outputs.isEmpty)
            XCTAssertTrue(provider?.received.isEmpty ?? true)
        }
    }

    @MainActor
    func testExplicitAnnotatedHandoffClosesAllOverlaysAndRunsOnce() async throws {
        let receiver = HandoffReceiver()
        let harness = try Harness(receiver: receiver)
        defer { harness.cleanup() }
        let annotation = Annotation(shape: .rectangle(from: CGPoint(x: 0.2, y: 0.2),
                                                     to: CGPoint(x: 0.8, y: 0.8)), color: .red)
        harness.controller.session.annotations = [annotation]
        let closed = expectation(description: "Receiver runs after overlays close")
        receiver.onReceive = {
            XCTAssertFalse(harness.controller.isActive)
            XCTAssertFalse(NSApp.windows.contains { $0.isVisible && $0.contentView is SelectionView })
            closed.fulfill()
        }
        let action = harness.controller.session.onHandoff
        action()
        action()
        await fulfillment(of: [harness.finished, closed], timeout: 3)
        XCTAssertEqual(harness.outputs, [.handoff])
        XCTAssertEqual(receiver.received.count, 1)
        let delivered = try XCTUnwrap(receiver.received.first)
        let expected = try XCTUnwrap(ScreenshotSaver.bitmapImage(in: AnnotationRenderer.render(
            base: harness.source, annotations: [annotation], pointScale: 1
        )))
        XCTAssertEqual(try rgba(delivered.image), try rgba(expected))
    }

    @MainActor
    func testHandoffCommitsPendingText() async throws {
        let receiver = HandoffReceiver()
        let harness = try Harness(receiver: receiver)
        defer { harness.cleanup() }
        harness.controller.session.tool = .text
        harness.view.mouseDown(with: mouse(.leftMouseDown, at: CGPoint(x: 140, y: 160)))
        let field = try XCTUnwrap(harness.view.pendingTextFieldForDebug)
        field.stringValue = "Pending text"
        (field.currentEditor() as? NSTextView)?.string = "Pending text"
        harness.controller.session.onHandoff()
        await fulfillment(of: [harness.finished], timeout: 3)
        XCTAssertNil(harness.view.pendingTextFieldForDebug)
        XCTAssertEqual(harness.payloads.first?.annotations.count, 1)
        XCTAssertEqual(receiver.received.count, 1)
    }

    @MainActor
    func testSingleAndMultipleWindowsWaitForCompositionAndIgnoreRepeatedClick() async throws {
        for count in [1, 2] {
            let receiver = HandoffReceiver()
            let started = expectation(description: "Window composition started")
            let gate = ImageGate()
            let harness = try Harness(receiver: receiver, windowCount: count) { targets, canvas, _ in
                XCTAssertEqual(targets.count, count)
                started.fulfill()
                await gate.wait()
                return WindowComposer.compose(
                    shots: targets.map { (TestFrames.frame(offset: 0), $0.rect) },
                    canvas: canvas, scale: 1
                )
            }
            defer { harness.cleanup() }
            await fulfillment(of: [started], timeout: 3)
            harness.controller.session.annotations = [
                Annotation(shape: .line(from: CGPoint(x: 0.1, y: 0.1),
                                        to: CGPoint(x: 0.9, y: 0.9)), color: .blue)
            ]
            harness.controller.session.onHandoff()
            harness.controller.session.onHandoff()
            XCTAssertTrue(receiver.received.isEmpty)
            XCTAssertTrue(harness.controller.isActive)
            gate.release()
            await fulfillment(of: [harness.finished], timeout: 3)
            XCTAssertEqual(harness.outputs, [.handoff])
            XCTAssertEqual(receiver.received.count, 1)
            let payload = try XCTUnwrap(harness.payloads.first)
            let composed = try XCTUnwrap(payload.base)
            let expected = try XCTUnwrap(ScreenshotSaver.bitmapImage(in: AnnotationRenderer.render(
                base: composed, annotations: payload.annotations, pointScale: 1
            )))
            XCTAssertEqual(try rgba(try XCTUnwrap(receiver.received.first).image), try rgba(expected))
        }
    }

    @MainActor
    func testFailedWindowCompositionDoesNotDeliverOrFallBackToDesktop() async throws {
        let receiver = HandoffReceiver()
        let failed = expectation(description: "Window capture failed")
        let harness = try Harness(receiver: receiver, windowCount: 1) { _, _, _ in
            failed.fulfill()
            return nil
        }
        defer { harness.cleanup() }
        await fulfillment(of: [failed], timeout: 3)
        harness.controller.session.onHandoff()
        // Waiting for a failed window task still completes on the next turn.
        await Task.yield()
        await Task.yield()
        XCTAssertTrue(harness.controller.isActive, "The existing window failure UI stays open")
        XCTAssertTrue(receiver.received.isEmpty)
        XCTAssertTrue(harness.outputs.isEmpty)
    }

    @MainActor
    func testCaptureFailureUsesExistingErrorPresentationAndDoesNotReceive() async throws {
        let receiver = HandoffReceiver()
        let coordinator = ScreenshotCoordinator(captureHandoffProvider: receiver)
        coordinator.screenRecordingGranted = { true }
        coordinator.regionCaptureHook = { _, _ in nil }
        var errors = 0
        coordinator.errorPresentationHook = { _ in errors += 1 }
        let screen = try XCTUnwrap(NSScreen.screens.first)
        await coordinator.finish(CapturePayload(rect: CGRect(x: 0, y: 0, width: 200, height: 100),
                                               screen: screen, annotations: [], base: nil,
                                               watermark: nil, watermarkVisible: false), .handoff)
        XCTAssertEqual(errors, 1)
        XCTAssertTrue(receiver.received.isEmpty)
    }

    @MainActor
    func testRecognitionSelectionDoesNotOfferHandoffOrChangeItsPixels() async throws {
        for receiver in [nil, HandoffReceiver(hidden: true), HandoffReceiver()] {
            let harness = try Harness(receiver: receiver, finishOnSelect: .recognizeText)
            defer { harness.cleanup() }
            XCTAssertNil(harness.view.toolbarHost)
            await fulfillment(of: [harness.finished], timeout: 3)
            XCTAssertEqual(harness.outputs, [.recognizeText])
            let image = try XCTUnwrap(harness.payloads.first?.base)
            XCTAssertEqual(try rgba(image), try rgba(harness.source))
            XCTAssertEqual(receiver?.buttonReads ?? 0, 0)
            XCTAssertTrue(receiver?.received.isEmpty ?? true)
        }
    }

    @MainActor
    func testExportPreferencesAreReadAtHandoffNotAtButtonDisplay() async throws {
        let key = ScreenshotPreferences.qualityKey
        let stored = UserDefaults.standard.object(forKey: key)
        defer {
            if let stored { UserDefaults.standard.set(stored, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }
        UserDefaults.standard.set(0.3, forKey: key)
        let receiver = HandoffReceiver()
        let harness = try Harness(receiver: receiver)
        defer { harness.cleanup() }
        UserDefaults.standard.set(0.8, forKey: key)
        harness.controller.session.onHandoff()
        await fulfillment(of: [harness.finished], timeout: 3)
        XCTAssertEqual(receiver.received.first?.exportSettings.quality, 0.8)
    }

    // MARK: - Helpers

    @MainActor
    private func toolbarSnapshot(_ session: CaptureSession) throws -> (size: CGSize, pixels: Data) {
        let host = NSHostingView(rootView: CaptureToolbarView(session: session))
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: host.fittingSize),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.close() }
        host.frame.size = host.fittingSize
        host.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return (host.fittingSize, try XCTUnwrap(bitmap.representation(using: .png, properties: [:])))
    }

    private func key(_ code: UInt16, _ text: String, in view: SelectionView) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                         windowNumber: view.window?.windowNumber ?? 0, context: nil,
                         characters: text, charactersIgnoringModifiers: text,
                         isARepeat: false, keyCode: code)!
    }

    private func mouse(_ type: NSEvent.EventType, at point: CGPoint,
                       flags: NSEvent.ModifierFlags = []) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: point, modifierFlags: flags, timestamp: 0,
                           windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    private func rgba(_ image: CGImage) throws -> Data {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try XCTUnwrap(CGContext(data: &bytes, width: image.width, height: image.height,
                                            bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                            space: space,
                                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return Data(bytes)
    }

    @MainActor
    private final class ImageGate {
        private var continuation: CheckedContinuation<Void, Never>?
        func wait() async { await withCheckedContinuation { continuation = $0 } }
        func release() { continuation?.resume(); continuation = nil }
    }

    @MainActor
    private final class Harness {
        let controller: SelectionController
        let coordinator: ScreenshotCoordinator
        let screen: NSScreen
        let source: CGImage
        let finished = XCTestExpectation(description: "Output pipeline completed")
        private(set) var view: SelectionView!
        var outputs: [CaptureSession.Output] = []
        var payloads: [CapturePayload] = []
        var cancellations = 0

        init(receiver: HandoffReceiver? = nil, windowCount: Int = 0,
             finishOnSelect: CaptureSession.Output? = nil,
             captureWindows: @escaping ([CaptureWindowTarget], CGRect, NSScreen) async -> CGImage? = { _, _, _ in nil }) throws {
            _ = NSApplication.shared
            screen = try XCTUnwrap(NSScreen.screens.first)
            source = try XCTUnwrap(TestFrames.frame(offset: 0).cropping(
                to: CGRect(x: 0, y: 0, width: 200, height: 150)
            ))
            coordinator = ScreenshotCoordinator(captureHandoffProvider: receiver)
            controller = SelectionController(captureHandoffProvider: receiver)
            let source = self.source
            coordinator.regionCaptureHook = { _, _ in source }
            coordinator.errorPresentationHook = { XCTFail("Unexpected capture error: \($0)") }
            let frame = screen.frame
            let region = CGRect(x: frame.minX + 100, y: frame.minY + 100, width: 200, height: 150)
            let primaryHeight = NSScreen.screens.first(where: { $0.frame.origin == .zero })?.frame.height ?? frame.height
            let windows = (0..<windowCount).map { i in
                PressWindow(id: CGWindowID(900 + i), layer: 101,
                            bounds: CGRect(x: region.minX + CGFloat(i * 120),
                                           y: primaryHeight - region.maxY, width: 100, height: 150))
            }
            controller.begin(
                onCapture: { [weak self] payload, output in
                    guard let self else { return }
                    outputs.append(output)
                    payloads.append(payload)
                    // Recognition is asserted at the routing boundary; do not
                    // open a recognition result window in this fixed-image test.
                    Task { @MainActor in
                        if output == .handoff { await self.coordinator.finish(payload, output) }
                        self.finished.fulfill()
                    }
                },
                onCancel: { [weak self] in self?.cancellations += 1 },
                captureBase: { _, _ in source },
                captureWindows: captureWindows,
                initialSelection: windowCount == 0 ? region : nil,
                pressWindows: windows,
                finishOnSelect: finishOnSelect
            )
            view = try XCTUnwrap(NSApp.windows.compactMap { $0.contentView as? SelectionView }
                .first { $0.window?.isVisible == true && $0.window?.frame == screen.frame })
            if windowCount > 0 {
                for i in 0..<windowCount {
                    let point = CGPoint(x: 140 + CGFloat(i * 120), y: 160)
                    let down = NSEvent.mouseEvent(with: .leftMouseDown, location: point,
                                                 modifierFlags: .shift, timestamp: 0, windowNumber: 0,
                                                 context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
                    view.mouseDown(with: down)
                }
                let enter = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                            timestamp: 0, windowNumber: 0, context: nil, characters: "\r",
                                            charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
                view.keyDown(with: enter)
            }
        }

        func cleanup() {
            if controller.isActive { view?.onCancel?() }
        }
    }
}

@MainActor
private final class HandoffReceiver: CaptureHandoffProvider {
    nonisolated let identifier = "test.workspace"
    var button: CaptureHandoffButton? {
        get { buttonReads += 1; return offeredButton }
        set { offeredButton = newValue }
    }
    private var offeredButton: CaptureHandoffButton?
    private(set) var buttonReads = 0
    var received: [CaptureHandoff] = []
    var onReceive: (() -> Void)?

    init(hidden: Bool = false) {
        offeredButton = hidden ? nil : CaptureHandoffButton(title: "Open workspace", systemImage: "arrow.up.forward")
    }

    func receive(_ handoff: CaptureHandoff) {
        received.append(handoff)
        onReceive?()
    }
}
