import CoreGraphics
import UniformTypeIdentifiers
import XCTest
import PanelumiCore

/// Compiles as an ordinary client of `PanelumiCore` under complete concurrency
/// checking, the way a receiver builds fixtures for its own `receive(_:)` tests.
final class CaptureHandoffContractTests: XCTestCase {
    func testPublicInitializersBuildOneAndTwoTimesFixtures() throws {
        let image = try makeImage(width: 4, height: 3)
        let settings = CaptureHandoff.ExportSettings(
            format: .heic,
            quality: 0.42,
            folder: URL(fileURLWithPath: "/tmp/fixture"),
            filenameStem: "Screenshot_2026-12-07"
        )
        XCTAssertEqual(settings.format, .heic)
        XCTAssertEqual(settings.quality, 0.42)
        XCTAssertEqual(settings.folder.path, "/tmp/fixture")
        XCTAssertEqual(settings.filenameStem, "Screenshot_2026-12-07")

        let one = CaptureHandoff(image: image, pixelsPerPoint: 1, exportSettings: settings)
        XCTAssertEqual(one.image.width, 4)
        XCTAssertEqual(one.image.height, 3)
        XCTAssertEqual(one.pixelsPerPoint, 1)
        XCTAssertNil(one.watermarkText)
        XCTAssertEqual(one.exportSettings, settings)

        let two = CaptureHandoff(
            image: image,
            pixelsPerPoint: 2,
            watermarkText: "hidden",
            exportSettings: settings
        )
        XCTAssertEqual(two.pixelsPerPoint, 2)
        XCTAssertEqual(two.watermarkText, "hidden")
        XCTAssertEqual(two.exportSettings, settings)
    }

    func testHandoffCanBeUsedFromAnIsolatedTask() async throws {
        let handoff = CaptureHandoff(
            image: try makeImage(width: 4, height: 3),
            pixelsPerPoint: 2,
            watermarkText: "hidden",
            exportSettings: CaptureHandoff.ExportSettings(
                format: .png,
                quality: 0.75,
                folder: URL(fileURLWithPath: "/tmp/handoff"),
                filenameStem: "Screenshot_2026-12-07"
            )
        )

        let result = await Task.detached {
            _ = requireSendable(handoff)
            return (handoff.image.width, handoff.pixelsPerPoint, handoff.watermarkText)
        }.value

        XCTAssertEqual(result.0, 4)
        XCTAssertEqual(result.1, 2)
        XCTAssertEqual(result.2, "hidden")
    }
}

/// Fails to compile when its argument is not `Sendable`; `Task.detached` on its
/// own can transfer a non-`Sendable` capture instead of requiring conformance.
private func requireSendable<T: Sendable>(_ value: T) -> T { value }

private func makeImage(width: Int, height: Int) throws -> CGImage {
    let context = try XCTUnwrap(CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    return try XCTUnwrap(context.makeImage())
}
