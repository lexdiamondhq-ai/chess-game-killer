import SwiftUI
import XCTest
@testable import ChessGameKiller

/// The app's small grey words (Alex's pick "A touch darker", 2026-12-22): easy to read on the
/// Middle and Light pages, and the same as ever on Dark.
@MainActor
final class QuietWordsTests: XCTestCase {
    /// The pages and cards the small words sit on: small text needs 4.5 to 1.
    func testTheyReadOnEveryMiddleAndLightPage() {
        let pages: [(name: String, hex: UInt32)] = [
            ("Middle page", 0xD9D0C2), ("Middle page, low", 0xCEC4B4), ("Middle card", 0xE8E0D4),
            ("cream card", 0xFAF2E6), ("Light page", 0xF5F2EC), ("Light card", 0xFFFFFF)
        ]
        for page in pages {
            XCTAssertGreaterThan(Self.contrast(of: .quiet, on: page.hex), 5, page.name)
        }
    }

    /// The plain color and the style are one grey, and Dark's is still the system's own.
    func testDarkKeepsTheSystemsGrey() throws {
        let dark = Self.shade(of: .quiet, .dark), system = Self.shade(of: .secondary, .dark)
        XCTAssertEqual(dark.red, system.red, accuracy: 0.01)
        XCTAssertEqual(dark.blue, system.blue, accuracy: 0.01)
        XCTAssertEqual(dark.opacity, system.opacity, accuracy: 0.01)

        let quiet = try darkest(Text("Grey").foregroundStyle(.quiet), .light)
        let plain = try darkest(Text("Grey").foregroundStyle(Color.quiet), .light)
        XCTAssertEqual(quiet, plain, accuracy: 3)
    }

    /// Drawn: darker than the system's grey on a light page, a step lighter for `.faint`, and in
    /// the dark the very same letters as before, also inside a row that is grey itself.
    func testTheWordsAreDrawnThatWay() throws {
        let light = try darkest(Text("Grey").foregroundStyle(.quiet), .light)
        XCTAssertLessThan(light, try darkest(Text("Grey").foregroundStyle(.secondary), .light) - 20)
        XCTAssertGreaterThan(try darkest(Text("Grey").foregroundStyle(.faint), .light), light + 5)

        XCTAssertEqual(try pixels(Text("Grey").foregroundStyle(.quiet), .dark),
                       try pixels(Text("Grey").foregroundStyle(.secondary), .dark))
        XCTAssertEqual(try pixels(Text("Grey").foregroundStyle(.faint), .dark),
                       try pixels(Text("Grey").foregroundStyle(.tertiary), .dark))
        XCTAssertEqual(try pixels(HStack { Text("In a row") }.foregroundStyle(.quiet), .dark),
                       try pixels(HStack { Text("In a row") }.foregroundStyle(.secondary), .dark))
    }

    // MARK: Helpers

    private static func shade(of color: Color, _ scheme: ColorScheme) -> Color.Resolved {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        return color.resolve(in: environment)
    }

    /// The contrast ratio of a light page's grey, laid over the page with its opacity.
    private static func contrast(of ink: Color, on hex: UInt32) -> Double {
        let grey = Self.shade(of: ink, .light)
        let page: [Double] = [Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255]
        let over = Double(grey.opacity)
        let inks: [Double] = [Double(grey.red), Double(grey.green), Double(grey.blue)]
        let mixed: [Double] = zip(inks, page).map { $0 * over + $1 * (1 - over) }
        let first = Self.luminance(mixed), second = Self.luminance(page)
        return (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }

    private static func luminance(_ rgb: [Double]) -> Double {
        let linear: [Double] = rgb.map { $0 <= 0.03928 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }

    /// The word on the page of its scheme, as red, green, blue and alpha bytes.
    private func pixels(_ word: some View, _ scheme: ColorScheme) throws -> [UInt8] {
        let page: Color = scheme == .dark ? .black : .white
        let renderer = ImageRenderer(content: word.font(.system(size: 34, weight: .bold)).padding(8)
            .background(page).environment(\.colorScheme, scheme))
        let image = try XCTUnwrap(renderer.cgImage)
        let context = try XCTUnwrap(CGContext(data: nil, width: image.width, height: image.height,
                                              bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let bytes = try XCTUnwrap(context.data)
        return [UInt8](UnsafeRawBufferPointer(start: bytes, count: image.width * 4 * image.height))
    }

    /// The darkest green byte in the picture: the heart of a letter's stroke.
    private func darkest(_ word: some View, _ scheme: ColorScheme) throws -> Double {
        let bytes = try pixels(word, scheme)
        let greens = stride(from: 1, to: bytes.count, by: 4).map { bytes[$0] }
        return Double(try XCTUnwrap(greens.min()))
    }
}
