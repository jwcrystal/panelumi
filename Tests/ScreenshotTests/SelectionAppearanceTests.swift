import AppKit
import XCTest
@testable import PanelumiCore

final class SelectionAppearanceTests: XCTestCase {
    private let opacities: [SelectionAppearance.Part: CGFloat] = [
        .takeoverOutline: 0.9,
        .editorOutline: 0.9,
        .regionOutline: 0.9,
        .addedWindowOutline: 0.9,
        .hoveredWindowOutline: 0.9,
        .regionHandle: 1,
        .annotationHandle: 1,
        .sizeLabel: 1,
        .selectionHint: 0.9,
        .diagonalCursorHalo: 0.95,
        .markerCursorFill: 0.95,
    ]

    func testDefaultUsesOriginalWhiteAtEveryDrawingPoint() {
        let appearance = SelectionAppearance()
        assertColors(appearance, base: .white)
        XCTAssertEqual(appearance.backdropOutlineColor, CGColor(gray: 1, alpha: 0.9))
    }

    func testSuppliedTintReachesEveryDrawingPointWithItsOriginalOpacity() {
        let tint = NSColor(srgbRed: 0.2, green: 0.4, blue: 0.6, alpha: 0.5)
        let appearance = SelectionAppearance(tint: tint)
        assertColors(appearance, base: tint)
        XCTAssertEqual(appearance.backdropOutlineColor, tint.withAlphaComponent(0.9).cgColor)
    }

    private func assertColors(_ appearance: SelectionAppearance, base: NSColor) {
        XCTAssertEqual(Set(opacities.keys), Set(SelectionAppearance.Part.allCases))
        for (part, opacity) in opacities {
            let color = appearance.color(for: part)
            let expected = base == .white && opacity == 1 ? NSColor.white : base.withAlphaComponent(opacity)
            XCTAssertEqual(color, expected, "\(part)")
            XCTAssertEqual(color.colorSpace, base.colorSpace, "\(part)")
            XCTAssertEqual(color.alphaComponent, opacity, "\(part)")
        }
    }
}
