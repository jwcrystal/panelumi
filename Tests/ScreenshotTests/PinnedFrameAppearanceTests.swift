import AppKit
import XCTest
@testable import PanelumiCore

/// The pin's optional frame: the picture must keep the exact rectangle it had
/// without a frame, while the window grows only by the band that holds it.
final class PinnedFrameAppearanceTests: XCTestCase {
    private static let red = NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
    private static let blue = NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)

    private func framed(_ lineWidth: CGFloat = 4, halo: NSColor? = PinnedFrameAppearanceTests.blue,
                        haloWidth: CGFloat = 6) throws -> PinnedFrameAppearance
    {
        try PinnedFrameAppearance(tint: Self.red, halo: halo, lineWidth: lineWidth, haloWidth: haloWidth)
    }

    private func widestFrame() throws -> PinnedFrameAppearance {
        try PinnedFrameAppearance(
            tint: Self.red,
            halo: Self.blue,
            lineWidth: PinnedFrameAppearance.maximumLineWidth,
            haloWidth: PinnedFrameAppearance.maximumHaloWidth
        )
    }

    /// The point under `anchor` as a fraction of the picture on screen, so two
    /// zooms can be compared without knowing either window's frame.
    @MainActor
    private func pictureFraction(under anchor: NSPoint, in window: PinnedWindow) throws -> NSPoint {
        let picture = try pictureRectInWindow(window)
        return NSPoint(
            x: (anchor.x - picture.minX) / picture.width,
            y: (anchor.y - picture.minY) / picture.height
        )
    }

    // MARK: - Geometry

    @MainActor
    func testNoFrameKeepsThePictureFillingTheWindowExactlyAsBefore() {
        let content = PinnedContentView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        content.layoutSubtreeIfNeeded()
        XCTAssertNil(content.frameAppearance)
        XCTAssertEqual(content.imageView.frame, content.bounds)

        let window = PinnedWindow(
            contentRect: NSRect(x: 100, y: 100, width: 400, height: 300),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.naturalSize = NSSize(width: 400, height: 300)
        XCTAssertEqual(window.zoom, 1, accuracy: 0.0001)
        XCTAssertEqual(window.frame.size, NSSize(width: 400, height: 300))
    }

    @MainActor
    func testFrameWidensTheWindowByTheBandOnEverySide() throws {
        let appearance = try framed()
        XCTAssertEqual(appearance.inset, 16)

        let content = PinnedContentView(frame: NSRect(x: 0, y: 0, width: 432, height: 332))
        content.frameAppearance = appearance
        content.syncZoom()
        XCTAssertEqual(content.imageView.frame, NSRect(x: 16, y: 16, width: 400, height: 300))
    }

    @MainActor
    func testHundredPercentKeepsThePictureAtTheCapturedRect() throws {
        let appearance = try framed()
        let region = CGRect(x: 100, y: 100, width: 400, height: 300)
        let window = try makeWindow(region: region, imageSize: region.size, appearance: appearance)

        XCTAssertEqual(window.zoom, 1, accuracy: 0.0001)
        XCTAssertEqual(window.frame.size, NSSize(width: 432, height: 332))
        XCTAssertEqual(try pictureRectInWindow(window), region)

        window.setZoom(1)
        XCTAssertEqual(window.zoom, 1, accuracy: 0.0001)
        XCTAssertEqual(try pictureRectInWindow(window), region)
    }

    @MainActor
    func testZoomingKeepsTheBandAroundThePicture() throws {
        let region = CGRect(x: 100, y: 100, width: 400, height: 300)
        let window = try makeWindow(region: region, imageSize: region.size, appearance: try framed())

        window.setZoom(2)
        XCTAssertEqual(window.zoom, 2, accuracy: 0.0001)
        XCTAssertEqual(window.frame.size, NSSize(width: 832, height: 632))

        let content = try XCTUnwrap(window.contentView as? PinnedContentView)
        XCTAssertEqual(content.imageView.frame.size, NSSize(width: 800, height: 600))
    }

    /// A frame keeps its band width at every zoom, so the anchor must be
    /// measured against the picture. Measured against the window, the point
    /// under the pointer drifts outward as the pin grows.
    @MainActor
    func testZoomWithAFrameKeepsThePointUnderThePointerOnTheSamePictureSpot() throws {
        let region = CGRect(x: 100, y: 100, width: 400, height: 300)
        let window = try makeWindow(region: region, imageSize: region.size, appearance: try framed())
        // A picture point away from the centre, so a centre-only rule cannot pass.
        let anchor = NSPoint(x: 140, y: 130)

        let before = try pictureFraction(under: anchor, in: window)
        XCTAssertEqual(before.x, 0.1, accuracy: 0.0001)
        XCTAssertEqual(before.y, 0.1, accuracy: 0.0001)

        window.setZoom(2, around: anchor)

        let after = try pictureFraction(under: anchor, in: window)
        XCTAssertEqual(after.x, before.x, accuracy: 0.0001)
        XCTAssertEqual(after.y, before.y, accuracy: 0.0001)

        // The picture grows about that point, and the 16 pt band stays outside it.
        XCTAssertEqual(
            try pictureRectInWindow(window),
            CGRect(x: 60, y: 70, width: 800, height: 600)
        )
    }

    /// Without a frame the anchor is the window's own point, exactly as before
    /// the frame existed.
    @MainActor
    func testZoomWithoutAFrameStillAnchorsAsTheWindowPointToday() throws {
        let window = PinnedWindow(
            contentRect: NSRect(x: 100, y: 100, width: 400, height: 300),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.naturalSize = NSSize(width: 400, height: 300)
        let anchor = NSPoint(x: 300, y: 250)

        window.setZoom(2, around: anchor)

        XCTAssertEqual(window.frame, NSRect(x: -100, y: -50, width: 800, height: 600))
    }

    // MARK: - Width limits

    func testNonFiniteWidthsAreRefusedInsteadOfClamped() {
        for width in [CGFloat.infinity, -CGFloat.infinity, CGFloat.nan] {
            XCTAssertThrowsError(try PinnedFrameAppearance(tint: Self.red, lineWidth: width)) { error in
                XCTAssertEqual(error as? PinnedFrameAppearance.InvalidWidth, .nonFinite)
            }
            XCTAssertThrowsError(try PinnedFrameAppearance(tint: Self.red, haloWidth: width)) { error in
                XCTAssertEqual(error as? PinnedFrameAppearance.InvalidWidth, .nonFinite)
            }
        }
    }

    func testWidthsAboveTheMaximumAreRefused() {
        XCTAssertThrowsError(
            try PinnedFrameAppearance(tint: Self.red, lineWidth: PinnedFrameAppearance.maximumLineWidth + 1)
        ) { error in
            XCTAssertEqual(error as? PinnedFrameAppearance.InvalidWidth, .lineWidthTooWide)
        }
        XCTAssertThrowsError(
            try PinnedFrameAppearance(
                tint: Self.red, halo: Self.blue, haloWidth: PinnedFrameAppearance.maximumHaloWidth + 1
            )
        ) { error in
            XCTAssertEqual(error as? PinnedFrameAppearance.InvalidWidth, .haloWidthTooWide)
        }
    }

    func testWidthsAtTheMaximumAreAccepted() throws {
        XCTAssertEqual(PinnedFrameAppearance.maximumLineWidth, 24)
        XCTAssertEqual(PinnedFrameAppearance.maximumHaloWidth, 12)
        let appearance = try widestFrame()
        XCTAssertEqual(appearance.lineWidth, 24)
        XCTAssertEqual(appearance.haloWidth, 12)
        XCTAssertEqual(appearance.inset, 48, "24 line + 12 halo on each side")
    }

    /// The widest allowed band must still leave a window a person can use:
    /// 400×300 picture plus 48 pt on every side, and half of the picture still
    /// showing 200×150 after a 50% zoom.
    @MainActor
    func testTheWidestAllowedFrameLeavesAUsableWindow() throws {
        let region = CGRect(x: 100, y: 100, width: 400, height: 300)
        let window = try makeWindow(region: region, imageSize: region.size, appearance: try widestFrame())

        XCTAssertEqual(window.frame.size, NSSize(width: 496, height: 396))
        XCTAssertEqual(try pictureRectInWindow(window), region)

        window.setZoom(0.5)
        let picture = try pictureRectInWindow(window)
        XCTAssertEqual(picture.width, 200, accuracy: 0.5)
        XCTAssertEqual(picture.height, 150, accuracy: 0.5)
        XCTAssertLessThanOrEqual(window.frame.width, 496)
        XCTAssertLessThanOrEqual(window.frame.height, 396)
    }

    // MARK: - Degenerate appearances

    /// Negative widths are clamped to zero rather than refused: the type stays
    /// total, and a caller passing a computed negative gets "no band" instead of
    /// a crash or a negative inset.
    func testNegativeWidthsClampToZero() throws {
        let appearance = try PinnedFrameAppearance(
            tint: Self.red, halo: Self.blue, lineWidth: -4, haloWidth: -6
        )
        XCTAssertEqual(appearance.lineWidth, 0)
        XCTAssertEqual(appearance.haloWidth, 0)
        XCTAssertEqual(appearance.inset, 0)
    }

    func testWhiteTintDrawsNothingLikeNil() throws {
        let white = try PinnedFrameAppearance(tint: .white, halo: Self.blue, lineWidth: 4, haloWidth: 6)
        XCTAssertEqual(white.inset, 0)

        let nearWhite = try PinnedFrameAppearance(
            tint: NSColor(srgbRed: 0.9999, green: 0.9999, blue: 0.9999, alpha: 1),
            lineWidth: 4
        )
        XCTAssertEqual(nearWhite.inset, 0)
    }

    func testLineWidthZeroDrawsNothing() throws {
        let appearance = try PinnedFrameAppearance(
            tint: Self.red, halo: Self.blue, lineWidth: 0, haloWidth: 6
        )
        XCTAssertEqual(appearance.inset, 0)
    }

    /// Suppression covers the halo too: a white tint or a zero line is no
    /// frame at all, even when a halo colour and width are set.
    func testWhiteTintOrZeroLineSuppressesTheWholeFrameIncludingTheHalo() throws {
        let white = try PinnedFrameAppearance(tint: .white, halo: Self.blue, lineWidth: 4, haloWidth: 6)
        let zeroLine = try PinnedFrameAppearance(tint: Self.red, halo: Self.blue, lineWidth: 0, haloWidth: 6)
        for appearance in [white, zeroLine] {
            XCTAssertEqual(appearance.haloOuterWidth, 6, "the halo is configured")
            XCTAssertEqual(appearance.haloInnerWidth, 6)
            XCTAssertEqual(appearance.inset, 0, "the frame, halo included, is suppressed")
        }
    }

    func testNilHaloKeepsTheLineAndDropsTheHaloBand() throws {
        let appearance = try PinnedFrameAppearance(tint: Self.red, halo: nil, lineWidth: 4, haloWidth: 6)
        XCTAssertEqual(appearance.inset, 4)
    }

    // MARK: - Rendering

    @MainActor
    func testFramePaintsOnlyOutsideThePicture() throws {
        let content = PinnedContentView(frame: NSRect(x: 0, y: 0, width: 120, height: 80))
        content.frameAppearance = try framed()
        content.syncZoom()
        let bitmap = try render(content)

        // Bands from the outside in: 6 pt halo, 4 pt line, 6 pt halo.
        let outerHalo = try color(bitmap, x: 3, y: 40, in: content)
        XCTAssertEqual(outerHalo.blueComponent, 1, accuracy: 0.02)
        XCTAssertEqual(outerHalo.redComponent, 0, accuracy: 0.02)

        let line = try color(bitmap, x: 8, y: 40, in: content)
        XCTAssertEqual(line.redComponent, 1, accuracy: 0.02)
        XCTAssertEqual(line.blueComponent, 0, accuracy: 0.02)

        let innerHalo = try color(bitmap, x: 13, y: 40, in: content)
        XCTAssertEqual(innerHalo.blueComponent, 1, accuracy: 0.02)

        let picture = try color(bitmap, x: 60, y: 40, in: content)
        XCTAssertEqual(picture.alphaComponent, 0, accuracy: 0.01, "the picture's own rectangle stays unpainted")

        // Just inside the picture's edge must stay clear too; a halo leaking
        // inward would paint these.
        for x in [17, 20] {
            let inside = try color(bitmap, x: CGFloat(x), y: 40, in: content)
            XCTAssertEqual(inside.alphaComponent, 0, accuracy: 0.01, "x=\(x) is inside the picture")
        }
    }

    @MainActor
    func testSuppressedAppearancesPaintNothing() throws {
        for appearance in [
            try PinnedFrameAppearance(tint: .white, halo: Self.blue, lineWidth: 4, haloWidth: 6),
            try PinnedFrameAppearance(tint: Self.red, halo: Self.blue, lineWidth: 0, haloWidth: 6),
        ] {
            let content = PinnedContentView(frame: NSRect(x: 0, y: 0, width: 120, height: 80))
            content.frameAppearance = appearance
            content.syncZoom()
            let bitmap = try render(content)
            for x in [1, 3, 8, 13, 60] {
                let pixel = try color(bitmap, x: CGFloat(x), y: 40, in: content)
                XCTAssertEqual(pixel.alphaComponent, 0, accuracy: 0.01, "x=\(x) should stay clear")
            }
        }
    }

    // MARK: - Timing

    @MainActor
    func testTheProviderIsAskedOnceForEachPin() throws {
        _ = NSApplication.shared
        var calls = 0
        let appearance = try framed()
        let coordinator = ScreenshotCoordinator(pinnedFrameAppearance: {
            calls += 1
            return appearance
        })

        XCTAssertEqual(calls, 0, "launching must not snapshot the appearance")

        let image = NSImage(size: NSSize(width: 120, height: 80))
        let region = CGRect(x: 40, y: 40, width: 120, height: 80)
        let first = coordinator.makePinnedWindow(image, at: region)
        XCTAssertEqual(calls, 1)
        let second = coordinator.makePinnedWindow(image, at: region)
        XCTAssertEqual(calls, 2, "each pin asks again")

        let firstRect = try pictureRectInWindow(first)
        let secondRect = try pictureRectInWindow(second)
        XCTAssertEqual(firstRect, region)
        XCTAssertEqual(secondRect, region)
    }

    // MARK: - Launch options

    func testLaunchOptionsDefaultHasNoPinnedFrameProvider() {
        XCTAssertNil(LaunchOptions().pinnedFrameAppearance)
    }

    @MainActor
    func testLaunchOptionsCarryTheProviderToTheCoordinator() {
        let options = LaunchOptions(pinnedFrameAppearance: { nil })
        XCTAssertNotEqual(options, LaunchOptions())

        let coordinator = PanelumiLauncher.makeDelegate(options).screenshotForDebug
        XCTAssertNotNil(coordinator.pinnedFrameAppearance)
    }

    // MARK: - Helpers

    @MainActor
    private func makeWindow(
        region: CGRect, imageSize: NSSize, appearance: PinnedFrameAppearance
    ) throws -> PinnedWindow {
        let inset = appearance.inset
        let window = PinnedWindow(
            contentRect: NSRect(
                x: region.origin.x - inset,
                y: region.origin.y - inset,
                width: imageSize.width + inset * 2,
                height: imageSize.height + inset * 2
            ),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.naturalSize = imageSize
        window.frameAppearance = appearance

        let content = PinnedContentView(frame: NSRect(
            origin: .zero,
            size: NSSize(width: imageSize.width + inset * 2, height: imageSize.height + inset * 2)
        ))
        content.frameAppearance = appearance
        content.naturalWidth = imageSize.width
        window.contentView = content
        content.syncZoom()
        return window
    }

    /// The picture's rectangle in screen coordinates, through the same
    /// conversion AppKit uses, so a wrong content offset cannot slip through.
    @MainActor
    private func pictureRectInWindow(_ window: PinnedWindow) throws -> CGRect {
        let content = try XCTUnwrap(window.contentView as? PinnedContentView)
        let inWindow = content.convert(content.imageView.frame, to: nil)
        return window.convertToScreen(inWindow)
    }

    @MainActor
    private func render(_ view: NSView) throws -> NSBitmapImageRep {
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        return bitmap
    }

    /// Samples a point in the view's coordinates; the cached bitmap can be at
    /// the display's backing scale, so pixels are mapped back through it.
    private func color(
        _ bitmap: NSBitmapImageRep, x: CGFloat, y: CGFloat, in view: NSView
    ) throws -> NSColor {
        let scale = CGFloat(bitmap.pixelsWide) / max(view.bounds.width, 1)
        return try color(bitmap, x: Int((x * scale).rounded(.down)), y: Int((y * scale).rounded(.down)))
    }

    private func color(_ bitmap: NSBitmapImageRep, x: Int, y: Int) throws -> NSColor {
        let color = try XCTUnwrap(bitmap.colorAt(x: x, y: y))
        return try XCTUnwrap(color.usingColorSpace(.sRGB))
    }
}
