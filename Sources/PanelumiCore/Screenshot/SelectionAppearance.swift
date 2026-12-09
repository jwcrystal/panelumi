import AppKit

/// The tint of the screenshot selection and editing frame.
///
/// The dim overlay stays black. Eyedropper hints and readouts, coordinate
/// text, and swatch borders stay white for legibility and do not use the tint.
/// Hosts should supply a light tint for contrast against the hint background.
/// The size label picks its own text colour instead: a dark tint is lifted
/// toward white until it clears the label's contrast floor
/// (`sizeLabelColor(on:minimum:)`). Custom colors from an embedding host
/// should use a black or white hairline to guarantee contrast.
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

    /// The size label's text colour: the tint while it clears `minimum` against
    /// `fill`, else the tint lifted toward white until it does. A host's brand
    /// colour can be dark, and the pill stays dark, so the text carries the
    /// contrast on its own instead of asking the host to pick a readable one.
    func sizeLabelColor(on fill: NSColor, minimum: CGFloat = 5) -> NSColor {
        let base = color(for: .sizeLabel).usingColorSpace(.sRGB) ?? .white
        guard Self.contrast(base, fill) < minimum else { return base }
        for step in 1...100 {
            let lifted = Self.mixing(base, withWhite: CGFloat(step) / 100)
            if Self.contrast(lifted, fill) >= minimum { return lifted }
        }
        return NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
    }

    /// `color` moved `fraction` of the way to white, one sRGB component at a
    /// time, so the brand keeps its hue and only its lightness changes.
    private static func mixing(_ color: NSColor, withWhite fraction: CGFloat) -> NSColor {
        func mix(_ value: CGFloat) -> CGFloat { value + (1 - value) * fraction }
        return NSColor(
            srgbRed: mix(color.redComponent),
            green: mix(color.greenComponent),
            blue: mix(color.blueComponent),
            alpha: 1
        )
    }

    /// WCAG contrast of two opaque colours, from 1 to 21.
    static func contrast(_ first: NSColor, _ second: NSColor) -> CGFloat {
        let a = luminance(first), b = luminance(second)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    private static func luminance(_ color: NSColor) -> CGFloat {
        let color = color.usingColorSpace(.sRGB) ?? color
        func linear(_ value: CGFloat) -> CGFloat {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(color.redComponent)
            + 0.7152 * linear(color.greenComponent)
            + 0.0722 * linear(color.blueComponent)
    }
}
