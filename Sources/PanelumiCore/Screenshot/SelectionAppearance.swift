import AppKit

/// The tint of the screenshot selection and editing frame.
public struct SelectionAppearance {
    enum Part: CaseIterable {
        case takeoverOutline
        case editorOutline
        case regionOutline
        case addedWindowOutline
        case hoveredWindowOutline
        case regionHandle
        case annotationHandle
        case sizeLabel
        case selectionHint
        case diagonalCursorHalo
        case markerCursorFill
    }

    private let tint: NSColor

    /// The frame applies its own opacity to the supplied tint.
    public init(tint: NSColor = .white) {
        self.tint = tint.withAlphaComponent(1)
    }

    func color(for part: Part) -> NSColor {
        switch part {
        case .takeoverOutline, .editorOutline, .regionOutline, .addedWindowOutline,
             .hoveredWindowOutline, .selectionHint:
            return tint.withAlphaComponent(0.9)
        case .diagonalCursorHalo, .markerCursorFill:
            return tint.withAlphaComponent(0.95)
        case .regionHandle, .annotationHandle, .sizeLabel:
            return tint
        }
    }

    var backdropOutlineColor: CGColor {
        let outline = color(for: .hoveredWindowOutline)
        // The fallback bitmap originally drew white in Core Graphics' device gray.
        if tint == .white {
            return CGColor(gray: 1, alpha: outline.alphaComponent)
        }
        return outline.cgColor
    }
}
