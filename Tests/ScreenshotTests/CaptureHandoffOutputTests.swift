import AppKit
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import PanelumiCore

final class CaptureHandoffOutputTests: XCTestCase {
    @MainActor
    func testOneAndTwoTimesPixelsWatermarksAndExportSnapshotsHaveNoOutputSideEffects() async throws {
        let preferences = PreferenceBackup()
        defer { preferences.restore() }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("handoff-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        UserDefaults.standard.set(folder.path, forKey: ScreenshotPreferences.folderKey)
        UserDefaults.standard.set("  team/shots.v1  ", forKey: ScreenshotPreferences.prefixKey)
        UserDefaults.standard.set(0.63, forKey: ScreenshotPreferences.qualityKey)
        let pasteboard = NSPasteboard.general
        let clipboard = pasteboard.changeCount
        let pins = NSApp?.windows.filter { $0 is PinnedWindow }.count ?? 0
        let screen = SampleScreen()

        for scale in [1, 2] {
            for format in ScreenshotPreferences.ImageFormat.allCases {
                for watermarkMode in ["visible", "hidden", "disabled"] {
                    UserDefaults.standard.set(format.rawValue, forKey: ScreenshotPreferences.formatKey)
                    let receiver = OutputReceiver()
                    let coordinator = ScreenshotCoordinator(captureHandoffProvider: receiver)
                    coordinator.errorPresentationHook = { XCTFail("Unexpected error: \($0)") }
                    let base = try XCTUnwrap(TestFrames.frame(offset: 0).cropping(
                        to: CGRect(x: 0, y: 0, width: 200 * scale, height: 150 * scale)
                    ))
                    let watermark: AnnotationRenderer.WatermarkOptions? = watermarkMode == "disabled"
                        ? nil : .init(text: "Sample signature", placement: .center, scale: 0.12, opacity: 1)
                    let annotations = [Annotation(shape: .rectangle(from: CGPoint(x: 0.1, y: 0.1),
                                                                    to: CGPoint(x: 0.8, y: 0.8)), color: .red)]
                    let payload = CapturePayload(rect: CGRect(x: 0, y: 0, width: 200, height: 150),
                                                 screen: screen, annotations: annotations, base: base,
                                                 watermark: watermark, watermarkVisible: watermarkMode == "visible")
                    let before = Date()
                    await coordinator.finish(payload, .handoff)
                    let after = Date()
                    XCTAssertEqual(receiver.received.count, 1)
                    let handoff = try XCTUnwrap(receiver.received.first)
                    XCTAssertEqual(handoff.image.width, 200 * scale)
                    XCTAssertEqual(handoff.image.height, 150 * scale)
                    XCTAssertEqual(handoff.pixelsPerPoint, CGFloat(scale))
                    XCTAssertEqual(handoff.watermarkText, watermark?.text)
                    let expected = try XCTUnwrap(ScreenshotSaver.bitmapImage(in: AnnotationRenderer.render(
                        base: base, annotations: annotations,
                        watermark: watermarkMode == "visible" ? watermark : nil,
                        pointScale: CGFloat(scale)
                    )))
                    XCTAssertEqual(try pixels(handoff.image), try pixels(expected))
                    let unmarked = try XCTUnwrap(ScreenshotSaver.bitmapImage(in: AnnotationRenderer.render(
                        base: base, annotations: annotations, pointScale: CGFloat(scale)
                    )))
                    if watermarkMode == "visible" {
                        XCTAssertNotEqual(try pixels(handoff.image), try pixels(unmarked))
                    } else {
                        XCTAssertEqual(try pixels(handoff.image), try pixels(unmarked))
                    }
                    XCTAssertEqual(handoff.exportSettings.format, format.utType)
                    XCTAssertEqual(handoff.exportSettings.quality, 0.63)
                    XCTAssertEqual(handoff.exportSettings.folder.path, folder.path)
                    let names = [before, after].map {
                        (ScreenshotPreferences.fileName(at: $0, format: format) as NSString).deletingPathExtension
                    }
                    XCTAssertTrue(names.contains(handoff.exportSettings.filenameStem))
                    XCTAssertTrue(handoff.exportSettings.filenameStem.hasPrefix("team-shots.v1_Screenshot_"))
                    XCTAssertEqual(clipboard, pasteboard.changeCount)
                    XCTAssertEqual(pins, NSApp?.windows.filter { $0 is PinnedWindow }.count ?? 0)
                    XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
                }
            }
        }
    }

    @MainActor
    func testExportSnapshotDoesNotTrackLaterPreferenceChanges() {
        let preferences = PreferenceBackup()
        defer { preferences.restore() }
        let date = Date(timeIntervalSince1970: 1_760_000_000)
        UserDefaults.standard.set("first", forKey: ScreenshotPreferences.prefixKey)
        UserDefaults.standard.set("jpeg", forKey: ScreenshotPreferences.formatKey)
        UserDefaults.standard.set(0.42, forKey: ScreenshotPreferences.qualityKey)
        UserDefaults.standard.set("/sample/first", forKey: ScreenshotPreferences.folderKey)
        let snapshot = CaptureHandoff.ExportSettings.current(at: date)
        UserDefaults.standard.set("second", forKey: ScreenshotPreferences.prefixKey)
        UserDefaults.standard.set("png", forKey: ScreenshotPreferences.formatKey)
        UserDefaults.standard.set(0.95, forKey: ScreenshotPreferences.qualityKey)
        UserDefaults.standard.set("/sample/second", forKey: ScreenshotPreferences.folderKey)
        XCTAssertEqual(snapshot.format, .jpeg)
        XCTAssertEqual(snapshot.quality, 0.42)
        XCTAssertEqual(snapshot.folder.path, "/sample/first")
        XCTAssertEqual(snapshot.filenameStem,
                       (ScreenshotPreferences.fileName(prefix: "first", at: date, format: .jpeg) as NSString)
                           .deletingPathExtension)
    }

    @MainActor
    func testOrdinaryCopySaveAndPinAreIdenticalWithAbsentHiddenAndVisibleProviders() async throws {
        let preferences = PreferenceBackup()
        defer { preferences.restore() }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ordinary-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        UserDefaults.standard.set(folder.path, forKey: ScreenshotPreferences.folderKey)
        UserDefaults.standard.set("ordinary", forKey: ScreenshotPreferences.prefixKey)
        UserDefaults.standard.set("png", forKey: ScreenshotPreferences.formatKey)
        let source = try XCTUnwrap(TestFrames.frame(offset: 0).cropping(
            to: CGRect(x: 0, y: 0, width: 400, height: 300)
        ))
        let watermark = AnnotationRenderer.WatermarkOptions(text: "Metadata only")
        let payload = CapturePayload(rect: CGRect(x: 0, y: 0, width: 200, height: 150),
                                     screen: SampleScreen(), annotations: [], base: source,
                                     watermark: watermark, watermarkVisible: false)
        let expected = try XCTUnwrap(ScreenshotSaver.bitmapImage(in: AnnotationRenderer.render(
            base: source, annotations: [], pointScale: 2
        )))
        let baseline = try XCTUnwrap(ScreenshotSaver.write(
            AnnotationRenderer.render(base: source, annotations: [], pointScale: 2),
            watermark: watermark, folder: folder.appendingPathComponent("baseline"),
            format: .png, quality: 0.9
        ))
        let baselineSource = try XCTUnwrap(CGImageSourceCreateWithURL(baseline as CFURL, nil))
        let baselineProperties = try XCTUnwrap(
            CGImageSourceCopyPropertiesAtIndex(baselineSource, 0, nil) as? [CFString: Any]
        )
        let baselinePNG = baselineProperties[kCGImagePropertyPNGDictionary] as? [CFString: Any]
        var copyPixels: [Data] = []
        var savedPixels: [Data] = []
        for receiver in [nil, OutputReceiver(hidden: true), OutputReceiver()] {
            let coordinator = ScreenshotCoordinator(captureHandoffProvider: receiver)
            coordinator.errorPresentationHook = { XCTFail("Unexpected ordinary output error: \($0)") }
            await coordinator.finish(payload, .copy)
            let copied = try XCTUnwrap(NSImage(pasteboard: .general))
            let copy = try XCTUnwrap(ScreenshotSaver.bitmapImage(in: copied))
            XCTAssertEqual(copy.width, expected.width)
            copyPixels.append(try pixels(copy))
            let clipboard = NSPasteboard.general.changeCount
            let filesBefore = Set((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
            await coordinator.finish(payload, .save)
            let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            let name = try XCTUnwrap(Set(files).subtracting(filesBefore).first)
            XCTAssertTrue(name.hasPrefix("ordinary_Screenshot_"))
            XCTAssertTrue(name.hasSuffix(".png"))
            let saved = try XCTUnwrap(CGImageSourceCreateWithURL(folder.appendingPathComponent(name) as CFURL, nil))
            XCTAssertEqual(CGImageSourceGetType(saved) as String?, UTType.png.identifier)
            savedPixels.append(try pixels(try XCTUnwrap(CGImageSourceCreateImageAtIndex(saved, 0, nil))))
            let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(saved, 0, nil) as? [CFString: Any])
            let png = properties[kCGImagePropertyPNGDictionary] as? [CFString: Any]
            XCTAssertEqual(png?[kCGImagePropertyPNGDescription] as? String,
                           baselinePNG?[kCGImagePropertyPNGDescription] as? String,
                           "Keep the existing writer's metadata behavior, including absent metadata")
            XCTAssertEqual(NSPasteboard.general.changeCount, clipboard)
            let pinsBefore = Set((NSApp?.windows ?? []).filter { $0 is PinnedWindow }.map(ObjectIdentifier.init))
            await coordinator.finish(payload, .pin)
            let pin = try XCTUnwrap(NSApp.windows.first {
                $0 is PinnedWindow && !pinsBefore.contains(ObjectIdentifier($0))
            })
            XCTAssertEqual(pin.frame.size, CGSize(width: 200, height: 150))
            XCTAssertTrue(pin.isVisible)
            XCTAssertEqual(NSPasteboard.general.changeCount, clipboard)
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).count, files.count)
            pin.isReleasedWhenClosed = false
            pin.close()
            XCTAssertTrue(receiver?.received.isEmpty ?? true)
        }
        XCTAssertEqual(copyPixels[0], copyPixels[1])
        XCTAssertEqual(copyPixels[0], copyPixels[2])
        XCTAssertEqual(savedPixels[0], savedPixels[1])
        XCTAssertEqual(savedPixels[0], savedPixels[2])
        XCTAssertEqual(savedPixels[0], try pixels(expected))
    }

    @MainActor
    func testOrdinarySaveStillUsesEveryFormatQualityDestinationAndWriteFailure() async throws {
        let preferences = PreferenceBackup()
        defer { preferences.restore() }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("save-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let receiver = OutputReceiver()
        let coordinator = ScreenshotCoordinator(captureHandoffProvider: receiver)
        var errors = 0
        coordinator.errorPresentationHook = { _ in errors += 1 }
        let payload = CapturePayload(rect: CGRect(x: 0, y: 0, width: 320, height: 240),
                                     screen: SampleScreen(), annotations: [], base: TestFrames.frame(offset: 0),
                                     watermark: .init(text: "Signature"), watermarkVisible: false)
        for format in ScreenshotPreferences.ImageFormat.allCases {
            var sizes: [Int] = []
            for quality in [0.1, 1.0] {
                let destination = folder.appendingPathComponent("\(format.rawValue)-\(quality)")
                UserDefaults.standard.set(destination.path, forKey: ScreenshotPreferences.folderKey)
                UserDefaults.standard.set(format.rawValue, forKey: ScreenshotPreferences.formatKey)
                UserDefaults.standard.set(quality, forKey: ScreenshotPreferences.qualityKey)
                await coordinator.finish(payload, .save)
                let urls = try FileManager.default.contentsOfDirectory(at: destination, includingPropertiesForKeys: nil)
                let url = try XCTUnwrap(urls.first)
                XCTAssertEqual(urls.count, 1)
                XCTAssertEqual(url.pathExtension, format.fileExtension)
                let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
                XCTAssertEqual(CGImageSourceGetType(source) as String?, format.utType.identifier)
                let props = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
                if format.isLossy {
                    let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any]
                    XCTAssertEqual(exif?[kCGImagePropertyExifUserComment] as? String, "Signature")
                }
                sizes.append(try Data(contentsOf: url).count)
            }
            if format.isLossy { XCTAssertGreaterThan(sizes[1], sizes[0]) }
            else { XCTAssertEqual(sizes[0], sizes[1], "PNG ignores lossy quality") }
        }
        let blocker = folder.appendingPathComponent("not-a-folder")
        try Data([0]).write(to: blocker)
        UserDefaults.standard.set(blocker.path, forKey: ScreenshotPreferences.folderKey)
        await coordinator.finish(payload, .save)
        XCTAssertEqual(errors, 1)
        XCTAssertTrue(receiver.received.isEmpty)
    }

    @MainActor
    func testSharedBitmapExtractionPrefersFullResolutionAndSupportsFallback() throws {
        let source = TestFrames.frame(offset: 0)
        let image = NSImage(size: CGSize(width: 320, height: 240))
        image.addRepresentation(NSBitmapImageRep(cgImage: source))
        let selected = try XCTUnwrap(ScreenshotSaver.bitmapImage(in: image))
        XCTAssertEqual(selected.width, 640)
        XCTAssertEqual(selected.height, 480)
        let drawn = NSImage(size: CGSize(width: 24, height: 16), flipped: false) { rect in
            NSColor.red.setFill()
            rect.fill()
            return true
        }
        XCTAssertNotNil(ScreenshotSaver.bitmapImage(in: drawn))
        XCTAssertNil(ScreenshotSaver.bitmapImage(in: NSImage(size: .zero)))
    }

    private func pixels(_ image: CGImage) throws -> Data {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = try XCTUnwrap(CGContext(data: &bytes, width: image.width, height: image.height,
                                            bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                            space: try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)),
                                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return Data(bytes)
    }
}

private final class SampleScreen: NSScreen {
    override var backingScaleFactor: CGFloat { 2 }
}

@MainActor
private final class OutputReceiver: CaptureHandoffProvider {
    nonisolated let identifier = "test.output"
    let button: CaptureHandoffButton?
    var received: [CaptureHandoff] = []
    init(hidden: Bool = false) {
        button = hidden ? nil : CaptureHandoffButton(title: "Open workspace", systemImage: "arrow.up.forward")
    }
    func receive(_ handoff: CaptureHandoff) { received.append(handoff) }
}

private struct PreferenceBackup {
    private let keys = [ScreenshotPreferences.folderKey, ScreenshotPreferences.prefixKey,
                        ScreenshotPreferences.formatKey, ScreenshotPreferences.qualityKey]
    private let values: [String: Any]
    init() {
        values = Dictionary(uniqueKeysWithValues: keys.compactMap { key in
            UserDefaults.standard.object(forKey: key).map { (key, $0) }
        })
    }
    func restore() {
        for key in keys {
            if let value = values[key] { UserDefaults.standard.set(value, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }
    }
}
