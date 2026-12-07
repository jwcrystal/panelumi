import AppKit

/// The tint of the screenshot selection and editing frame.
///
/// The dim overlay stays black. Eyedropper hints and readouts, coordinate
/// text, and swatch borders stay white for legibility and do not use the tint.
/// Hosts should supply a light tint for contrast against the label and hint
/// backgrounds. Pro's custom colors should use a black or white hairline to
/// guarantee contrast.
public struct SelectionAppearance: Sendable {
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

    /// Resolves the tint at creation so it stays fixed throughout a capture.
    /// The frame applies its own opacity.
    public init(tint: NSColor = .white) {
        self.tint = (tint.usingType(.componentBased) ?? tint).withAlphaComponent(1)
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
        // Keep Generic Gray so the default white converts and blends in the
        // captured image's color space just as the white fallback frame does.
        if tint == .white {
            return CGColor(gray: 1, alpha: outline.alphaComponent)
        }
        return outline.cgColor
    }
}
