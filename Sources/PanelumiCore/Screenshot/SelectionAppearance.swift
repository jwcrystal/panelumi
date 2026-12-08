import AppKit

/// The tint of the screenshot selection and editing frame.
///
/// The dim overlay stays black. Eyedropper hints and readouts, coordinate
/// text, and swatch borders stay white for legibility and do not use the tint.
/// Hosts should supply a light tint for contrast against the label and hint
/// backgrounds. Custom colors from an embedding host should use a black or
/// white hairline to guarantee contrast.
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
    private let partTints: [Part: NSColor]

    /// Resolves the tint at creation so it stays fixed throughout a capture.
    /// The frame applies its own opacity.
    public init(tint: NSColor = .white) {
        self.init(tint: tint, partTints: [:])
    }

    // Distinct tints let bitmap tests detect parts with the same opacity being swapped.
    init(tint: NSColor, partTints: [Part: NSColor]) {
        self.tint = (tint.usingType(.componentBased) ?? tint).withAlphaComponent(1)
        self.partTints = partTints.mapValues { ($0.usingType(.componentBased) ?? $0).withAlphaComponent(1) }
    }

    func color(for part: Part) -> NSColor {
        let tint = partTints[part] ?? tint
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
        // Keep Generic Gray to preserve how the default white converts into
        // the captured image's color space and blends with its pixels.
        if (partTints[.hoveredWindowOutline] ?? tint) == .white {
            return CGColor(gray: 1, alpha: outline.alphaComponent)
        }
        return outline.cgColor
    }
}
