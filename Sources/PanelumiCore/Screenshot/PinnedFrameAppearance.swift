import AppKit

/// The frame drawn around a pinned screenshot, outside the picture.
///
/// A host supplies explicit colours. From the outside in: halo, tint line,
/// halo. The picture keeps its exact rectangle; the window grows to hold the
/// bands.
public struct PinnedFrameAppearance: Sendable, Equatable {
    /// The widest line ``lineWidth`` may be, in points: the band grows the
    /// window on every side, so a wider line would crowd out the picture.
    public static let maximumLineWidth: CGFloat = 24

    /// The widest halo on each side of the line, in points: half the line's
    /// limit, since it is painted on both sides.
    public static let maximumHaloWidth: CGFloat = 12

    /// Why the initialiser refused a width.
    public enum InvalidWidth: Error, Equatable {
        case nonFinite
        case lineWidthTooWide
        case haloWidthTooWide
    }

    /// The colour of the main line.
    public let tint: NSColor
    /// The halo colour on both sides of the line, or nil for a line alone.
    public let halo: NSColor?
    /// The line's width in points; negatives clamp to zero, since settings
    /// express "no line" as a zero rather than a mistake.
    public let lineWidth: CGFloat
    /// The halo's width in points on each side of the line; negatives clamp
    /// like ``lineWidth``.
    public let haloWidth: CGFloat

    /// - Throws: ``InvalidWidth`` for a non-finite width, or one past its
    ///   maximum. Non-finite is refused rather than clamped: it would make the
    ///   window's size and origin non-finite, which AppKit cannot place.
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
    /// White, or a zero line width, draws nothing against the default white
    /// backdrop, so it takes the zero-inset path and suppresses the halo too:
    /// a halo alone is not a frame.
    var inset: CGFloat {
        guard !isSuppressed else { return 0 }
        return lineWidth + haloOuterWidth + haloInnerWidth
    }

    var haloOuterWidth: CGFloat {
        halo != nil ? haloWidth : 0
    }

    var haloInnerWidth: CGFloat {
        halo != nil ? haloWidth : 0
    }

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
