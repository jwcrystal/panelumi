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

        let region = CGRect(x: 20, y: 20, width: 120, height: 80)
        let outline = CGRect(x: 40, y: 99.75, width: 1, height: 0.25)
        firstView.presetSelection(region)
        XCTAssertNotNil(firstView.toolbarHost)
        try assertPixels(in: firstView, area: outline, color: first, opacity: 0.9, "first editor outline")
        XCTAssertEqual(calls, 1)

        controller.abort()
        begin()
        let secondView = try XCTUnwrap(controller.keyTarget())
        XCTAssertEqual(calls, 2)
        secondView.presetSelection(region)
        try assertPixels(in: secondView, area: outline, color: second, opacity: 0.9, "next capture's editor outline")
        try assertPixels(in: firstView, area: outline, color: first, opacity: 0.9, "retained editor outline")
    }

    private let partTints: [SelectionAppearance.Part: NSColor] = [
        .regionOutline: .cyan,
        .editorOutline: .magenta,
        .takeoverOutline: .yellow,
        .addedWindowOutline: .green,
        .hoveredWindowOutline: .orange,
        .regionHandle: .red,
        .annotationHandle: .blue,
        .sizeLabel: NSColor(srgbRed: 0.35, green: 1, blue: 0.7, alpha: 1),
        .selectionHint: NSColor(srgbRed: 0.8, green: 0.5, blue: 1, alpha: 1),
        .diagonalCursorHalo: NSColor(srgbRed: 0.25, green: 0.65, blue: 0.75, alpha: 1),
        .markerCursorFill: NSColor(srgbRed: 0.75, green: 0.3, blue: 0.55, alpha: 1),
    ]

    @MainActor
    func testSelectingAndEditingDrawTheirOwnOutlinesHandlesAndText() throws {
        let view = try makeView()
        let region = CGRect(x: 100, y: 100, width: 220, height: 110)
        let corner = CGPoint(x: region.maxX, y: region.maxY)
        view.mouseDown(with: try mouse(.leftMouseDown, at: region.origin))
        view.mouseDragged(with: try mouse(.leftMouseDragged, at: corner))
        XCTAssertEqual(view.selection, region)
        XCTAssertFalse(view.isEditing)

        let outline = CGRect(x: 130, y: 209.75, width: 1, height: 0.25)
        let handle = CGRect(x: 319, y: 210.5, width: 2, height: 1)
        try assertPixels(in: view, area: outline, for: .regionOutline, opacity: 0.9)
        try assertPixels(in: view, area: handle, for: .regionHandle)
        try assertPixels(in: view, area: CGRect(x: 107, y: 221, width: 130, height: 18), for: .sizeLabel)
        try assertPixels(in: view, area: CGRect(x: 100, y: 42, width: 480, height: 18),
                         for: .selectionHint, opacity: 0.9)

        view.mouseUp(with: try mouse(.leftMouseUp, at: corner))
        XCTAssertTrue(view.isEditing)

        // The editor keeps the size readout too, above the region while the
        // toolbar is not there.
        try assertPixels(in: view, area: CGRect(x: region.minX, y: region.maxY + 9, width: 160, height: 26),
                         for: .sizeLabel)
        view.session.tool = .select
        view.session.annotations = [
            Annotation(
                shape: .rectangle(from: CGPoint(x: 0.25, y: 0.25), to: CGPoint(x: 0.75, y: 0.75)),
                style: AnnotationStyle()
            ),
        ]
        view.session.selectionIndex = 0
        let annotation = try XCTUnwrap(view.annotationFrameForDebug(0))
        try assertPixels(in: view, area: outline, for: .editorOutline, opacity: 0.9)
        try assertPixels(in: view, area: handle, for: .regionHandle)
        try assertPixels(in: view, area: CGRect(x: annotation.minX - 2, y: annotation.maxY + 1, width: 4, height: 1),
                         for: .annotationHandle)

        view.isTakeoverOwner = true
        view.session.takeoverActive = true
        try assertPixels(in: view, area: outline, for: .takeoverOutline, opacity: 0.9)
    }

    @MainActor
    func testEditorSizeLabelFallsInsideTheBottomLeftCornerLikeTheSelectionPhase() throws {
        let view = try makeView()
        // Against the bottom of the screen the region leaves no room below, so
        // `toolbarOrigin` moves the toolbar above it, and the pill has no side
        // of its own.
        let region = CGRect(x: 100, y: 8, width: 220, height: 80)
        view.presetSelection(region)
        let toolbar = try XCTUnwrap(view.toolbarHost).frame
        XCTAssertGreaterThanOrEqual(toolbar.minY, region.maxY, "the toolbar moved above the region")

        let frame = view.sizeLabelFrameForDebug(in: region, editor: true)
        XCTAssertEqual(frame.minX, region.minX, accuracy: 0.5, "in the bottom-left corner")
        XCTAssertEqual(frame.minY, region.minY + 8, accuracy: 0.5)
        XCTAssertLessThanOrEqual(frame.maxY, region.maxY, "inside the region")
        XCTAssertFalse(toolbar.intersects(frame), "the size label keeps off the toolbar")
        try assertPixels(in: view, area: frame, for: .sizeLabel)
    }

    @MainActor
    func testEditorSizeLabelSitsBelowTheRegionWhenTheToolbarIsAbove() throws {
        let view = try makeView()
        // Too little room below for the toolbar, enough for the pill.
        let region = CGRect(x: 100, y: 40, width: 220, height: 80)
        view.presetSelection(region)
        let toolbar = try XCTUnwrap(view.toolbarHost).frame
        XCTAssertGreaterThanOrEqual(toolbar.minY, region.maxY, "the toolbar moved above the region")

        let frame = view.sizeLabelFrameForDebug(in: region, editor: true)
        XCTAssertLessThanOrEqual(frame.maxY, region.minY, "the pill is below the region")
        XCTAssertGreaterThanOrEqual(frame.minY, view.bounds.minY, "and on screen")
        try assertPixels(in: view, area: frame, for: .sizeLabel)
    }

    @MainActor
    func testEditorSizeLabelTakesTheTopRightWhenAToolbarInsideReachesTheBottomLeft() throws {
        let view = try makeView()
        let region = view.bounds
        view.presetSelection(region)
        let toolbar = try XCTUnwrap(view.toolbarHost).frame
        XCTAssertGreaterThanOrEqual(toolbar.minY, region.minY, "the toolbar is inside the region")
        XCTAssertLessThanOrEqual(toolbar.maxY, region.maxY)
        XCTAssertLessThan(toolbar.minX, region.minX + 90, "and reaches the bottom-left corner")

        let frame = view.sizeLabelFrameForDebug(in: region, editor: true)
        XCTAssertGreaterThanOrEqual(frame.minY, toolbar.maxY, "the pill is above the toolbar")
        XCTAssertEqual(frame.maxX, region.maxX - 8, accuracy: 0.5, "in the right corner")
        XCTAssertGreaterThan(frame.minX, region.midX, "never over a window's top-left buttons")
        try assertPixels(in: view, area: frame, for: .sizeLabel)
    }

    @MainActor
    func testEditorSizeLabelKeepsTheSelectionPhaseSpotBesideACentredToolbar() throws {
        // Wide enough that the centred toolbar leaves the bottom-left corner
        // alone, and starting past the colour hint's corner, so both phases
        // find the same spot.
        let view = try makeView(size: NSSize(width: 1600, height: 280))
        let region = CGRect(x: 260, y: 0, width: 1340, height: 280)
        view.presetSelection(region)
        let toolbar = try XCTUnwrap(view.toolbarHost).frame
        XCTAssertGreaterThan(toolbar.minX, region.minX + 90, "the toolbar is centred and leaves the corner free")

        let frame = view.sizeLabelFrameForDebug(in: region, editor: true)
        XCTAssertEqual(frame, view.sizeLabelFrameForDebug(in: region, editor: false),
                       "the pill does not move when the editor opens")
        XCTAssertFalse(toolbar.intersects(frame))
        try assertPixels(in: view, area: frame, for: .sizeLabel)
    }

    @MainActor
    func testSizeLabelStaysOnScreenAtTheRightEdge() throws {
        let view = try makeView()
        // A narrow strip against the right edge: starting at the region's left
        // edge, the pill would run off the screen.
        let strip = CGRect(x: 632, y: 40, width: 36, height: 200)
        view.mouseDown(with: try mouse(.leftMouseDown, at: strip.origin))
        view.mouseDragged(with: try mouse(.leftMouseDragged, at: CGPoint(x: strip.maxX, y: strip.maxY)))
        XCTAssertEqual(view.selection, strip)

        let selecting = view.sizeLabelFrameForDebug(in: strip, editor: false)
        XCTAssertTrue(view.bounds.contains(selecting), "the size label stays inside the screen")
        try assertPixels(in: view, area: selecting, for: .sizeLabel)

        view.presetSelection(strip)
        XCTAssertTrue(view.isEditing)
        let editing = view.sizeLabelFrameForDebug(in: strip, editor: true)
        XCTAssertTrue(view.bounds.contains(editing), "the editor's size label stays inside the screen")
    }

    @MainActor
    func testSelectionSizeLabelLeavesTheColourHintAlone() throws {
        let view = try makeView()
        // A strip from edge to edge has the pill inside it, in the bottom-left
        // corner: right where the colour hint sits whenever the region starts
        // near the screen's left edge.
        let strip = CGRect(x: 100, y: 0, width: 36, height: 280)
        view.mouseDown(with: try mouse(.leftMouseDown, at: strip.origin))
        view.mouseDragged(with: try mouse(.leftMouseDragged, at: CGPoint(x: strip.maxX, y: strip.maxY)))
        XCTAssertEqual(view.selection, strip)

        let frame = view.sizeLabelFrameForDebug(in: strip, editor: false)
        XCTAssertEqual(frame.maxX, strip.maxX - 8, accuracy: 0.5, "in the top-right corner")
        XCTAssertGreaterThanOrEqual(frame.minY, strip.midY, "away from the colour hint at the bottom-left")
        try assertPixels(in: view, area: frame, for: .sizeLabel)

        // Away from the hint, the corner is the one the selection phase always used.
        let right = CGRect(x: 400, y: 0, width: 36, height: 280)
        view.mouseDown(with: try mouse(.leftMouseDown, at: right.origin))
        view.mouseDragged(with: try mouse(.leftMouseDragged, at: CGPoint(x: right.maxX, y: right.maxY)))
        XCTAssertEqual(view.selection, right)
        let bottomLeft = view.sizeLabelFrameForDebug(in: right, editor: false)
        XCTAssertEqual(bottomLeft.minY, right.minY + 8, accuracy: 0.5)
        XCTAssertEqual(bottomLeft.minX, right.minX, accuracy: 0.5)
        try assertPixels(in: view, area: bottomLeft, for: .sizeLabel)
    }

    @MainActor
    func testTheDrawnSizeLabelLiftsADarkTint() throws {
        let indigo = NSColor(srgbRed: 79 / 255, green: 70 / 255, blue: 229 / 255, alpha: 1)
        let view = try makeView(labelTint: indigo)
        let region = CGRect(x: 100, y: 100, width: 220, height: 110)
        view.mouseDown(with: try mouse(.leftMouseDown, at: region.origin))
        view.mouseDragged(with: try mouse(.leftMouseDragged, at: CGPoint(x: region.maxX, y: region.maxY)))
        XCTAssertEqual(view.selection, region)

        let lifted = SelectionAppearance(tint: indigo).sizeLabelColor(on: SelectionView.sizeLabelBackdrop)
        XCTAssertNotEqual(lifted.usingColorSpace(.sRGB), indigo.usingColorSpace(.sRGB))
        try assertPixels(in: view, area: view.sizeLabelFrameForDebug(in: region, editor: false),
                         color: lifted, opacity: 1, "lifted size label")
    }

    @MainActor
    func testASizeLabelInsideTheRegionIsLiftedAgainstTheUndimmedImage() throws {
        let indigo = NSColor(srgbRed: 79 / 255, green: 70 / 255, blue: 229 / 255, alpha: 1)
        let view = try makeView(labelTint: indigo)
        // Against the bottom of the screen the toolbar moves above the region,
        // and the pill goes inside it, over the undimmed image.
        let region = CGRect(x: 100, y: 8, width: 220, height: 80)
        view.presetSelection(region)
        let frame = view.sizeLabelFrameForDebug(in: region, editor: true)
        XCTAssertTrue(region.contains(frame), "the pill is inside the region")

        let lifted = SelectionAppearance(tint: indigo).sizeLabelColor(on: SelectionView.sizeLabelBackdropInsideRegion)
        try assertPixels(in: view, area: frame, color: lifted, opacity: 1, "size label lifted against the undimmed image")
    }

    @MainActor
    func testASizeLabelWiderThanTheRegionIsLiftedAgainstTheUndimmedImage() throws {
        let indigo = NSColor(srgbRed: 79 / 255, green: 70 / 255, blue: 229 / 255, alpha: 1)
        let view = try makeView(labelTint: indigo)
        // A strip from edge to edge, away from the colour hint in the
        // bottom-left corner: the pill has to sit inside it, and is wider than
        // it, so part of the text is over the undimmed image.
        let strip = CGRect(x: 400, y: 0, width: 36, height: 280)
        view.mouseDown(with: try mouse(.leftMouseDown, at: strip.origin))
        view.mouseDragged(with: try mouse(.leftMouseDragged, at: CGPoint(x: strip.maxX, y: strip.maxY)))
        XCTAssertEqual(view.selection, strip)

        let frame = view.sizeLabelFrameForDebug(in: strip, editor: false)
        XCTAssertTrue(strip.intersects(frame), "the pill sits inside the strip")
        XCTAssertFalse(strip.contains(frame), "and is wider than it")
        let lifted = SelectionAppearance(tint: indigo).sizeLabelColor(on: SelectionView.sizeLabelBackdropInsideRegion)
        try assertPixels(in: view, area: frame, color: lifted, opacity: 1, "size label lifted against the undimmed image")
    }

    @MainActor
    func testHoverAndAddedWindowHaveDistinctOutlines() throws {
        let added = CGRect(x: 100, y: 100, width: 120, height: 85)
        let hovered = CGRect(x: 300, y: 100, width: 120, height: 85)
        let view = try makeView(windows: [added, hovered])
        let hoverPoint = CGPoint(x: hovered.midX, y: hovered.midY)
        let hoverEdge = CGRect(x: 300, y: 120, width: 0.25, height: 30)
        view.primeHover(at: hoverPoint)
        XCTAssertEqual(view.hovered?.rect, hovered)
        try assertPixels(in: view, area: hoverEdge, for: .hoveredWindowOutline, opacity: 0.9)

        view.mouseDown(with: try mouse(.leftMouseDown, at: CGPoint(x: added.midX, y: added.midY), modifiers: .shift))
        XCTAssertEqual(view.selection, added)
        view.primeHover(at: hoverPoint)
        // Sample outside the 1-pt region outline, within the 1.5-pt dashed window outline.
        try assertPixels(in: view, area: CGRect(x: 99.25, y: 120, width: 0.25, height: 30),
                         for: .addedWindowOutline, opacity: 0.9)
        try assertPixels(in: view, area: hoverEdge, for: .hoveredWindowOutline, opacity: 0.9)
    }

    @MainActor
    func testInitialBackdropUsesTheViewsHoverTintWhenRenderingFails() throws {
        let hovered = CGRect(x: 100, y: 100, width: 120, height: 85)
        let view = try makeView(windows: [hovered])
        view.primeHover(at: CGPoint(x: hovered.midX, y: hovered.midY))
        XCTAssertEqual(view.hovered?.rect, hovered)

        let bitmap = try makeBitmap(bounds: view.bounds, scale: 2)
        bitmap.setFillColor(CGColor(gray: 0, alpha: 1))
        bitmap.fill(view.bounds)
        let frozen = try XCTUnwrap(bitmap.makeImage())
        SelectionController.installInitialBackdrop(on: view, frozenScreen: frozen, scale: 2, render: { _ in nil })
        let contents = try XCTUnwrap(view.layer?.contents)
        guard CFGetTypeID(contents as CFTypeRef) == CGImage.typeID else {
            XCTFail("Expected the fallback bitmap on the layer")
            return
        }
        bitmap.draw(contents as! CGImage, in: view.bounds)
        try assertPixels(
            in: bitmap, scale: 2, area: CGRect(x: 100, y: 130, width: 0.5, height: 0.5),
            color: try XCTUnwrap(partTints[.hoveredWindowOutline]), opacity: 0.9, "fallback hover outline"
        )
    }

    @MainActor
    func testDiagonalResizeCursorDrawsItsHaloTint() throws {
        // Absolute RGB values shift with the display profile and the runner's
        // compositing, so compare two tints against each other instead: a
        // colour-managed shift moves both the same way, while dropping the tint
        // leaves the two renders identical.
        let warm = NSColor(srgbRed: 1, green: 0.45, blue: 0.05, alpha: 1)
        let cool = NSColor(srgbRed: 0.05, green: 0.45, blue: 1, alpha: 1)
        let warmCursor = try makeView(haloTint: warm).diagonalCursor(for: .bottomLeft)
        let coolCursor = try makeView(haloTint: cool).diagonalCursor(for: .bottomLeft)
        let scale = nativeScale(of: warmCursor.image)
        let warmRaster = try renderCursor(warmCursor, scale: scale)
        let coolRaster = try renderCursor(coolCursor, scale: scale)
        XCTAssertEqual(warmRaster.width, coolRaster.width)
        XCTAssertEqual(warmRaster.height, coolRaster.height)

        var drawn = 0
        var halo = 0
        var differing = 0
        var warmKeepsOrder = 0
        var coolKeepsOrder = 0
        for y in 0..<warmRaster.height {
            for x in 0..<warmRaster.width {
                let index = y * warmRaster.bytesPerRow + x * 4
                let warmPixel = Array(warmRaster.bytes[index..<index + 4])
                let coolPixel = Array(coolRaster.bytes[index..<index + 4])
                guard warmPixel[3] > 32 else { continue }
                drawn += 1
                // Brighter than the black shaft, so this pixel is halo.
                if Int(warmPixel[0]) + Int(warmPixel[1]) + Int(warmPixel[2]) > 60 { halo += 1 }
                let delta = (0..<3).map { abs(Int(warmPixel[$0]) - Int(coolPixel[$0])) }.max() ?? 0
                guard delta > 24 else { continue }
                differing += 1
                if warmPixel[0] > warmPixel[2] { warmKeepsOrder += 1 }
                if coolPixel[2] > coolPixel[0] { coolKeepsOrder += 1 }
            }
        }
        guard drawn > 0 else {
            throw XCTSkip("The runner rendered no cursor pixels, so the tint cannot be compared")
        }
        XCTAssertGreaterThan(halo, 0, "The cursor drew no halo brighter than its black shaft")
        XCTAssertGreaterThanOrEqual(differing, 8, "Both tints drew the same halo pixels")
        XCTAssertGreaterThanOrEqual(warmKeepsOrder, 8, "The warm render does not lean red")
        XCTAssertGreaterThanOrEqual(coolKeepsOrder, 8, "The cool render does not lean blue")
    }

    @MainActor
    func testHighlighterCursorDrawsItsFillTint() throws {
        let view = try makeView()
        let cursor = view.cursor(for: .highlighter)
        try assertCursorPixels(in: cursor, area: CGRect(x: 4, y: 12, width: 1, height: 2),
                               for: .markerCursorFill)
    }

    @MainActor
    private func makeView(
        windows: [CGRect] = [], haloTint: NSColor? = nil, labelTint: NSColor? = nil,
        size: NSSize = NSSize(width: 680, height: 280)
    ) throws -> SelectionView {
        _ = NSApplication.shared
        guard let screen = NSScreen.screens.first else { throw XCTSkip("Needs a screen for the selection view") }
        let primaryHeight = NSScreen.screens.first(where: { $0.frame.origin == .zero })?.frame.height
            ?? screen.frame.height
        let pressWindows = windows.enumerated().map { index, rect in
            PressWindow(
                id: CGWindowID(index + 1), layer: 0,
                bounds: CGRect(x: screen.frame.minX + rect.minX, y: primaryHeight - screen.frame.minY - rect.maxY,
                               width: rect.width, height: rect.height)
            )
        }
        var tints = partTints
        if let haloTint { tints[.diagonalCursorHalo] = haloTint }
        if let labelTint { tints[.sizeLabel] = labelTint }
        let view = SelectionView(
            screen: screen, session: CaptureSession(), captureBase: { _, _ in nil },
            pressWindows: pressWindows, appearance: SelectionAppearance(tint: .purple, partTints: tints)
        )
        view.setFrameSize(size)
        return view
    }

    private func mouse(
        _ type: NSEvent.EventType, at point: CGPoint, modifiers: NSEvent.ModifierFlags = []
    ) throws -> NSEvent {
        try XCTUnwrap(NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: modifiers, timestamp: 0,
            windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
    }

    private func makeBitmap(bounds: CGRect, scale: Int) throws -> CGContext {
        let bitmap = try XCTUnwrap(CGContext(
            data: nil, width: Int(bounds.width) * scale, height: Int(bounds.height) * scale,
            bitsPerComponent: 8, bytesPerRow: 0, space: try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        bitmap.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
        return bitmap
    }

    @MainActor
    private func assertPixels(
        in view: SelectionView, area: CGRect, for part: SelectionAppearance.Part, opacity: CGFloat = 1,
        line: UInt = #line
    ) throws {
        let color = try XCTUnwrap(partTints[part])
        try assertPixels(in: view, area: area, color: color, opacity: opacity, "\(part)", line: line)
    }

    @MainActor
    private func assertPixels(
        in view: SelectionView, area: CGRect, color: NSColor, opacity: CGFloat, _ label: String, line: UInt = #line
    ) throws {
        let scale = 4
        let bitmap = try makeBitmap(bounds: view.bounds, scale: scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: bitmap, flipped: false)
        view.draw(view.bounds)
        NSGraphicsContext.restoreGraphicsState()
        try assertPixels(in: bitmap, scale: scale, area: area, color: color, opacity: opacity, label, line: line)
    }

    @MainActor
    private func assertCursorPixels(
        in cursor: NSCursor, area: CGRect, scale: Int = 4, for part: SelectionAppearance.Part,
        line: UInt = #line
    ) throws {
        let image = cursor.image
        let bounds = CGRect(origin: .zero, size: image.size)
        let bitmap = try makeBitmap(bounds: bounds, scale: scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: bitmap, flipped: false)
        image.draw(in: bounds)
        NSGraphicsContext.restoreGraphicsState()
        try assertPixels(in: bitmap, scale: scale, area: area, color: try XCTUnwrap(partTints[part]),
                         opacity: 0.95, "\(part)", line: line)
    }

    /// The scale of the image's pixels against its point size.
    private func nativeScale(of image: NSImage) -> Int {
        guard image.size.width > 0, let rep = image.representations.first else { return 1 }
        return max(1, Int((CGFloat(rep.pixelsWide) / image.size.width).rounded()))
    }

    private struct CursorRaster {
        let bytes: [UInt8]
        let width: Int
        let height: Int
        let bytesPerRow: Int
    }

    /// Draws the cursor into an sRGB bitmap of its own and copies the pixels out.
    @MainActor
    private func renderCursor(_ cursor: NSCursor, scale: Int) throws -> CursorRaster {
        let image = cursor.image
        let bounds = CGRect(origin: .zero, size: image.size)
        let bitmap = try makeBitmap(bounds: bounds, scale: scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: bitmap, flipped: false)
        image.draw(in: bounds)
        NSGraphicsContext.restoreGraphicsState()
        let data = try XCTUnwrap(bitmap.data)
        let bytes = Array(UnsafeBufferPointer(
            start: data.assumingMemoryBound(to: UInt8.self), count: bitmap.bytesPerRow * bitmap.height
        ))
        return CursorRaster(
            bytes: bytes, width: bitmap.width, height: bitmap.height, bytesPerRow: bitmap.bytesPerRow
        )
    }

    private func assertPixels(
        in bitmap: CGContext, scale: Int, area: CGRect, color: NSColor, opacity: CGFloat,
        _ label: String, line: UInt = #line
    ) throws {
        let rgb = try XCTUnwrap(color.usingColorSpace(.sRGB))
        let expected = [rgb.redComponent, rgb.greenComponent, rgb.blueComponent].map {
            Int(($0 * opacity * 255).rounded())
        }
        let bytes = try XCTUnwrap(bitmap.data).assumingMemoryBound(to: UInt8.self)
        var nearest = Int.max
        let rect = area.applying(CGAffineTransform(scaleX: CGFloat(scale), y: CGFloat(scale))).integral
        for y in Int(rect.minY)..<Int(rect.maxY) {
            for x in Int(rect.minX)..<Int(rect.maxX) {
                let index = (bitmap.height - 1 - y) * bitmap.bytesPerRow + x * 4
                let difference = expected.indices.map { abs(Int(bytes[index + $0]) - expected[$0]) }.max() ?? 0
                nearest = min(nearest, difference)
            }
        }
        // Search for fully covered glyph pixels without depending on exact font rasterization.
        XCTAssertLessThanOrEqual(nearest, 5, "\(label): no pixel matching \(expected) in \(area)", line: line)
    }
}
