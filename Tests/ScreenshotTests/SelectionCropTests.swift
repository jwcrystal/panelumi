import AppKit
import XCTest
@testable import PanelumiCore

/// While a selection is dragged its image follows it: the part of the source
/// image under the new rect, not the whole one stretched to fit. Both rects
/// are in the view's bottom-left space and the crop is taken in the image's
/// top-left pixels, so the flip is worth a test of its own.
final class SelectionCropTests: XCTestCase {
    private let base = CGRect(x: 100, y: 200, width: 100, height: 50)

    /// A 2× image for `base`: the left half red, the right half blue.
    private func halves() throws -> CGImage {
        let context = try XCTUnwrap(CGContext(
            data: nil,
            width: 200,
            height: 100,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(NSColor.red.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
        context.setFillColor(NSColor.blue.cgColor)
        context.fill(CGRect(x: 100, y: 0, width: 100, height: 100))
        return try XCTUnwrap(context.makeImage())
    }

    /// A 2× image for `base`: the top half green, the bottom half white.
    private func bands() throws -> CGImage {
        let context = try XCTUnwrap(CGContext(
            data: nil,
            width: 200,
            height: 100,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(NSColor.white.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: 200, height: 100))
        context.setFillColor(NSColor.green.cgColor)
        // Drawing coordinates: the top of the bitmap is the far side of y.
        context.fill(CGRect(x: 0, y: 50, width: 200, height: 50))
        return try XCTUnwrap(context.makeImage())
    }

    func testTheRightHalfIsTheRightHalf() throws {
        let image = try halves()
        let cropped = try XCTUnwrap(
            WindowStencil.crop(image, to: CGRect(x: 150, y: 200, width: 50, height: 50), within: base)
        )

        XCTAssertEqual(cropped.width, 100, "2× pixels for 50 points")
        XCTAssertEqual(cropped.height, 100)

        let colour = try XCTUnwrap(SelectionView.srgbPixel(of: cropped, column: 50, row: 50))
        XCTAssertGreaterThan(colour.blueComponent, 0.9)
        XCTAssertLessThan(colour.redComponent, 0.1)
    }

    func testTheTopOfTheSelectionIsTheTopOfTheImage() throws {
        let image = try bands()

        let top = try XCTUnwrap(
            WindowStencil.crop(image, to: CGRect(x: 100, y: 225, width: 100, height: 25), within: base)
        )
        XCTAssertEqual(top.height, 50)
        let topColour = try XCTUnwrap(SelectionView.srgbPixel(of: top, column: 50, row: 10))
        XCTAssertGreaterThan(topColour.greenComponent, 0.9, "The selection's top edge takes the image's first rows")

        let bottom = try XCTUnwrap(
            WindowStencil.crop(image, to: CGRect(x: 100, y: 200, width: 100, height: 25), within: base)
        )
        let bottomColour = try XCTUnwrap(SelectionView.srgbPixel(of: bottom, column: 50, row: 10))
        XCTAssertGreaterThan(bottomColour.redComponent, 0.9, "And its bottom edge the last ones")
        XCTAssertGreaterThan(bottomColour.greenComponent, 0.9)
    }

    func testARectOutsideTheImageIsClippedToIt() throws {
        let image = try halves()
        let cropped = try XCTUnwrap(
            WindowStencil.crop(image, to: CGRect(x: 150, y: 200, width: 100, height: 50), within: base)
        )
        XCTAssertEqual(cropped.width, 100, "Only the half the image has")

        XCTAssertNil(
            WindowStencil.crop(image, to: CGRect(x: 400, y: 200, width: 50, height: 50), within: base),
            "Nothing under a rect the image does not reach"
        )
    }
}
