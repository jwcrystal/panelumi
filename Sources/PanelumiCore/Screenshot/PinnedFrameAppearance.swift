import AppKit

/// The frame drawn around a pinned screenshot, outside the picture.
///
/// A host supplies explicit colours; nothing here reads the app's own
/// preferences or palette. The frame is painted in three nested bands, from
/// the outside in: an outer halo, the tint line, and an inner halo. The
/// picture keeps the exact rectangle it would have without a frame; the window
/// grows by the band on every side to hold it.
public struct PinnedFrameAppearance: Sendable, Equatable {
    /// The widest line `lineWidth` may be, in points.
    ///
    /// The frame grows the pin window by the whole band on every side, so the
    /// line has to stay small next to the picture. 24 pt keeps the band at
    /// most 48 pt per side even with the widest halo, which is still a line
    /// around a screenshot rather than a wall of colour.
    public static let maximumLineWidth: CGFloat = 24

    /// The widest halo `haloWidth` may be on each side of the line, in points.
    ///
    /// Half of the line's own limit: the halo is painted twice, once on each
    /// side of the line, so it costs twice as much of the picture's window.
    public static let maximumHaloWidth: CGFloat = 12

    /// Why the initialiser refused a width.
    public enum InvalidWidth: Error, Equatable {
        /// `lineWidth` or `haloWidth` was NaN or an infinity.
        case nonFinite
        /// `lineWidth` was wider than `maximumLineWidth`.
        case lineWidthTooWide
        /// `haloWidth` was wider than `maximumHaloWidth`.
        case haloWidthTooWide
    }

    /// The colour of the main line.
    public let tint: NSColor
    /// The halo colour on both sides of the line, or nil for a line alone.
    public let halo: NSColor?
    /// The line's width in points, at most ``maximumLineWidth``.
    ///
    /// Negative values are clamped to zero. A caller may compute the width
    /// from settings, where "no line" is a zero rather than a mistake, so
    /// clamping is safer than crashing.
    public let lineWidth: CGFloat
    /// The halo's width in points on each side of the line, at most
    /// ``maximumHaloWidth``. Negative values are clamped to zero, for the
    /// same reason as ``lineWidth``.
    public let haloWidth: CGFloat

    /// - Throws: ``InvalidWidth`` when a width is not finite, or wider than
    ///   its maximum. Non-finite widths are refused rather than clamped: an
    ///   infinity in the inset would make the window's size and origin
    ///   non-finite, which AppKit cannot draw or place.
    public init(
        tint: NSColor,
        halo: NSColor? = nil,
        lineWidth: CGFloat = 1,
        haloWidth: CGFloat = 0
    ) throws {
        guard lineWidth.isFinite, haloWidth.isFinite else {
            throw InvalidWidth.nonFinite
        }
        let line = max(0, lineWidth)
        let haloBand = max(0, haloWidth)
        guard line <= Self.maximumLineWidth else { throw InvalidWidth.lineWidthTooWide }
        guard haloBand <= Self.maximumHaloWidth else { throw InvalidWidth.haloWidthTooWide }

        self.tint = tint
        self.halo = halo
        self.lineWidth = line
        self.haloWidth = haloBand
    }

    /// How far the frame reaches in from the window edge, per side.
    ///
    /// A white tint, or a line width of zero, is the same as no frame: there is
    /// nothing to see against the default white backdrop, so both take the
    /// zero-inset path instead of drawing invisible pixels. That suppresses
    /// the halo too, even when a halo colour and width are set, because a
    /// halo alone is not a frame.
    ///
    /// The initialiser keeps each width finite and at most its maximum, so the
    /// sum here is finite as well: at most 24 + 12 + 12 = 48 points per side.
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
