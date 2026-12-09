import AppKit

/// The frame drawn around a pinned screenshot, outside the picture.
///
/// A host supplies explicit colours; nothing here reads the app's own
/// preferences or palette. The frame is painted in three nested bands, from
/// the outside in: an outer halo, the tint line, and an inner halo. The
/// picture keeps the exact rectangle it would have without a frame; the window
/// grows by the band on every side to hold it.
public struct PinnedFrameAppearance: Sendable, Equatable {
    /// The colour of the main line.
    public let tint: NSColor
    /// The halo colour on both sides of the line, or nil for a line alone.
    public let halo: NSColor?
    /// The line's width in points. Negative values are clamped to zero.
    public let lineWidth: CGFloat
    /// The halo's width in points on each side of the line. Negative values are
    /// clamped to zero.
    public let haloWidth: CGFloat

    public init(
        tint: NSColor,
        halo: NSColor? = nil,
        lineWidth: CGFloat = 1,
        haloWidth: CGFloat = 0
    ) {
        self.tint = tint
        self.halo = halo
        self.lineWidth = max(0, lineWidth)
        self.haloWidth = max(0, haloWidth)
    }

    /// How far the frame reaches in from the window edge, per side.
    ///
    /// A white tint, or a line width of zero, is the same as no frame: there is
    /// nothing to see against the default white backdrop, so both take the
    /// zero-inset path instead of drawing invisible pixels.
    var inset: CGFloat {
        guard !isSuppressed else { return 0 }
        return lineWidth + haloOuterWidth + haloInnerWidth
    }

    /// The halo band on the window's side of the line.
    var haloOuterWidth: CGFloat {
        halo != nil ? haloWidth : 0
    }

    /// The halo band on the picture's side of the line.
    var haloInnerWidth: CGFloat {
        halo != nil ? haloWidth : 0
    }

    /// A line with nothing to show: zero width, or white.
    var isSuppressed: Bool {
        lineWidth <= 0 || Self.isWhite(tint)
    }

    private static func isWhite(_ color: NSColor) -> Bool {
        guard let srgb = color.usingColorSpace(.sRGB) else { return false }
        let tolerance: CGFloat = 0.001
        return srgb.redComponent >= 1 - tolerance
            && srgb.greenComponent >= 1 - tolerance
            && srgb.blueComponent >= 1 - tolerance
    }
}
