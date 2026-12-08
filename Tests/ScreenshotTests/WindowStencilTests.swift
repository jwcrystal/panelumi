import AppKit
import XCTest
@testable import PanelumiCore

/// A window that was still key at the press keeps the frozen frame's pixels;
/// the window capture only decides where they show through.
final class WindowStencilTests: XCTestCase {
    private func solid(_ colour: NSColor, width: Int, height: Int) throws -> CGImage {
        let context = try XCTUnwrap(CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(colour.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return try XCTUnwrap(context.makeImage())
    }

    /// The frozen frame: a red rectangle.
    private func frozen() throws -> CGImage {
        try solid(.red, width: 100, height: 100)
    }

    /// The window: opaque in its middle only, so a corner and an unpainted
    /// strip are left for the desktop to show through.
    private func windowShape() throws -> CGImage {
        let context = try XCTUnwrap(CGContext(
            data: nil,
            width: 100,
            height: 100,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.clear(CGRect(x: 0, y: 0, width: 100, height: 100))
        // Its own colour is the inactive one the stencil replaces.
        context.setFillColor(NSColor.gray.cgColor)
        context.fill(CGRect(x: 10, y: 10, width: 80, height: 70))
        return try XCTUnwrap(context.makeImage())
    }

    func testTheFrozenPixelsShowThroughTheWindowShape() throws {
        let stencilled = try XCTUnwrap(
            WindowStencil.pixels(of: try frozen(), shapedBy: try windowShape())
        )

        XCTAssertEqual(stencilled.width, 100)
        XCTAssertEqual(stencilled.height, 100)
        // Drawing coordinates: (50, 50) is inside the window's painted middle.
        let inside = try XCTUnwrap(colour(of: stencilled, at: CGPoint(x: 50, y: 50)))
        XCTAssertEqual(inside.redComponent, 1, accuracy: 0.02, "The frame's red, not the window's grey")
        XCTAssertLessThan(inside.greenComponent, 0.02)
        XCTAssertGreaterThan(inside.alphaComponent, 0.98)

        // (50, 90) is above the painted part: nothing is drawn there.
        let outside = try XCTUnwrap(colour(of: stencilled, at: CGPoint(x: 50, y: 90)))
        XCTAssertLessThan(outside.alphaComponent, 0.02, "The window's transparent part stays transparent")
    }

    func testAWindowWithoutPixelsChangesNothing() throws {
        let empty = try XCTUnwrap(CGContext(
            data: nil,
            width: 100,
            height: 100,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ).flatMap { context -> CGImage? in
            context.clear(CGRect(x: 0, y: 0, width: 100, height: 100))
            return context.makeImage()
        })

        let stencilled = try XCTUnwrap(WindowStencil.pixels(of: try frozen(), shapedBy: empty))
        for point in [CGPoint(x: 50, y: 50), CGPoint(x: 5, y: 5)] {
            let colour = try XCTUnwrap(colour(of: stencilled, at: point))
            XCTAssertLessThan(colour.alphaComponent, 0.02, "An empty window keeps nothing of the frame")
        }
    }

    /// Reads one pixel in the image's own top-left space, the way the trim does.
    private func colour(of image: CGImage, at point: CGPoint) -> NSColor? {
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(
            data: &pixel,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(
            image,
            in: CGRect(
                x: -point.x,
                y: point.y - CGFloat(image.height) + 1,
                width: CGFloat(image.width),
                height: CGFloat(image.height)
            )
        )
        return NSColor(
            srgbRed: CGFloat(pixel[0]) / 255,
            green: CGFloat(pixel[1]) / 255,
            blue: CGFloat(pixel[2]) / 255,
            alpha: CGFloat(pixel[3]) / 255
        )
    }
}
