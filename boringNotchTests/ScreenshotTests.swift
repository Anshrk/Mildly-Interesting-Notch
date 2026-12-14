//
//  ScreenshotTests.swift
//  boringNotchTests
//
//  The screenshot code that needs no screen: area conversion, PNG encoding,
//  colour text and text recognition (OCR) on a picture drawn here.
//

import AppKit
import ImageIO
import XCTest
@testable import Mildly_Interesting_Notch

@MainActor
final class ScreenshotTests: XCTestCase {
    // MARK: - Area conversion

    func testAreaOnTheMainDisplayFlipsToTopLeftOrigin() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let rect = CGRect(x: 100, y: 200, width: 300, height: 150)
        // 150 tall at y 200 from the bottom: its top is 350 up, so 550 down from the top.
        XCTAssertEqual(ScreenshotManager.displayRect(for: rect, onScreenFrame: screen),
                       CGRect(x: 100, y: 550, width: 300, height: 150))
    }

    func testAreaOnASecondDisplayIsRelativeToThatDisplay() {
        // A display to the right and lower, as macOS lays out screens (y grows upward).
        let screen = CGRect(x: 1440, y: -200, width: 1920, height: 1080)
        let rect = CGRect(x: 1500, y: 0, width: 200, height: 100)
        XCTAssertEqual(ScreenshotManager.displayRect(for: rect, onScreenFrame: screen),
                       CGRect(x: 60, y: 780, width: 200, height: 100))
    }

    func testTheWholeScreenConvertsToTheWholeDisplay() {
        let screen = CGRect(x: -1920, y: 100, width: 1920, height: 1080)
        XCTAssertEqual(ScreenshotManager.displayRect(for: screen, onScreenFrame: screen),
                       CGRect(x: 0, y: 0, width: 1920, height: 1080))
    }

    func testSizeIsNeverChangedByTheConversion() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        for size in [CGSize(width: 1, height: 1), CGSize(width: 333.5, height: 77.25)] {
            let converted = ScreenshotManager.displayRect(for: CGRect(origin: CGPoint(x: 40, y: 60), size: size), onScreenFrame: screen)
            XCTAssertEqual(converted.size, size)
        }
    }

    // MARK: - Images

    private func image(width: Int, height: Int, color: CGColor = CGColor(red: 1, green: 0, blue: 0, alpha: 1)) throws -> CGImage {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(color)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return try XCTUnwrap(context.makeImage())
    }

    func testPNGDataIsARealPNGOfTheSameSize() throws {
        let data = try XCTUnwrap(ScreenshotManager.pngData(try image(width: 40, height: 20), scale: 2))
        XCTAssertEqual(Array(data.prefix(8)), [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A], "PNG signature")
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        let decoded = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        XCTAssertEqual(decoded.width, 40)
        XCTAssertEqual(decoded.height, 20)
    }

    func testPNGIsTaggedWithTheScreensResolution() throws {
        for (scale, dpi) in [(CGFloat(1), 72.0), (2, 144.0)] {
            let data = try XCTUnwrap(ScreenshotManager.pngData(try image(width: 10, height: 10), scale: scale))
            let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
            let props = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
            XCTAssertEqual(props[kCGImagePropertyDPIWidth] as? Double ?? 0, dpi, accuracy: 0.5, "scale \(scale)")
        }
    }

    private func pixel(of image: CGImage) throws -> [UInt8] {
        var out = [UInt8](repeating: 0, count: 4)
        let context = try XCTUnwrap(out.withUnsafeMutableBytes {
            CGContext(data: $0.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        })
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return out
    }

    func testPNGGivesBackTheSamePixelsAsTheOriginal() throws {
        for color in [CGColor(red: 1, green: 0, blue: 0, alpha: 1), CGColor(red: 0.2, green: 0.6, blue: 0.9, alpha: 1)] {
            let original = try image(width: 4, height: 4, color: color)
            let data = try XCTUnwrap(ScreenshotManager.pngData(original, scale: 1))
            let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
            let decoded = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
            let before = try pixel(of: original), after = try pixel(of: decoded)
            for i in 0..<4 { XCTAssertEqual(Int(before[i]), Int(after[i]), accuracy: 2, "channel \(i)") }
        }
    }

    // MARK: - Colour text

    private func srgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: 1) }

    func testHexColorsAreUppercaseAndPadded() {
        XCTAssertEqual(ScreenshotManager.format(srgb(0, 0, 0), asRGB: false), "#000000")
        XCTAssertEqual(ScreenshotManager.format(srgb(1, 1, 1), asRGB: false), "#FFFFFF")
        XCTAssertEqual(ScreenshotManager.format(srgb(1, 0.5, 0), asRGB: false), "#FF8000")
        XCTAssertEqual(ScreenshotManager.format(srgb(3 / 255, 10 / 255, 171 / 255), asRGB: false), "#030AAB")
    }

    func testRGBFormat() {
        XCTAssertEqual(ScreenshotManager.format(srgb(1, 0.5, 0), asRGB: true), "rgb(255, 128, 0)")
        XCTAssertEqual(ScreenshotManager.format(srgb(0, 0, 0), asRGB: true), "rgb(0, 0, 0)")
    }

    // MARK: - Text recognition

    func testRecognizesTextDrawnOnAnImage() async throws {
        let width = 900, height = 220
        let context = try XCTUnwrap(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let graphics = NSGraphicsContext(cgContext: context, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        ("Hello Notch 2026" as NSString).draw(
            at: NSPoint(x: 30, y: 60),
            withAttributes: [.font: NSFont.systemFont(ofSize: 90, weight: .bold), .foregroundColor: NSColor.black]
        )
        NSGraphicsContext.restoreGraphicsState()

        let text = await ScreenshotManager.recognizeText(in: try XCTUnwrap(context.makeImage()))
        XCTAssertTrue(text.localizedCaseInsensitiveContains("hello"), "got: \(text)")
        XCTAssertTrue(text.contains("2026"), "got: \(text)")
    }

    func testABlankImageGivesNoText() async throws {
        let text = await ScreenshotManager.recognizeText(in: try image(width: 200, height: 100, color: CGColor(red: 1, green: 1, blue: 1, alpha: 1)))
        XCTAssertTrue(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "got: \(text)")
    }
}
