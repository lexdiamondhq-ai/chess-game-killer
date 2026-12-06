import AVFoundation
import SwiftUI
import UIKit
import XCTest
@testable import ChessGameKiller

/// The opening as the app starts: "The Awakening" — ember eye ignites first in pure obsidian
/// dark, molten gold traces through the Gilded Knight's baroque filigree over a mirror-black
/// floor, and Cormorant Garamond "Beauty of Chess" rises before dissolving into Home.
@MainActor
final class OpeningTests: XCTestCase {
    /// All three 1024x1024 Gilded Knight plates are in the app with transparency.
    func testTheHeroKnightIsInTheApp() throws {
        let names = [
            GildedKnightOpening.heroImageName,
            GildedKnightOpening.filigreeImageName,
            GildedKnightOpening.eyeImageName,
        ]
        for name in names {
            let image = try XCTUnwrap(UIImage(named: name), "\(name) is missing from the app")
            let cg = try XCTUnwrap(image.cgImage)
            XCTAssertEqual(cg.width, 1024, "\(name) width should be 1024")
            XCTAssertEqual(cg.height, 1024, "\(name) height should be 1024")
            let alpha = cg.alphaInfo
            XCTAssertTrue(
                alpha == .premultipliedFirst || alpha == .premultipliedLast ||
                alpha == .first || alpha == .last,
                "\(name) should carry an alpha channel, got \(alpha.rawValue)"
            )
        }
    }

    /// The bespoke Awakening audio cue is in the app and covers the full opening.
    func testTheAwakeningAudioIsInTheApp() async throws {
        let url = try XCTUnwrap(GildedKnightOpening.audioURL, "opening-awakening.mp3 is missing from the app")
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.loadTracks(withMediaType: .audio)
        XCTAssertFalse(tracks.isEmpty, "opening-awakening.mp3 has lost its sound")
        let seconds = try await asset.load(.duration).seconds
        typealias Beat = GildedKnightOpening.Beat
        XCTAssertGreaterThanOrEqual(seconds, Beat.dissolves + Beat.dissolveLength - 0.05)
    }

    /// The title's two faces are in the app.
    func testTheTitleFontsAreInTheApp() {
        XCTAssertNotNil(UIFont(name: GildedKnightOpening.titleFont, size: 20))
        XCTAssertNotNil(UIFont(name: GildedKnightOpening.titleItalicFont, size: 20))
    }

    /// The choreography beats stay in order and finish within 4 seconds.
    func testTheBeats() {
        typealias Beat = GildedKnightOpening.Beat
        XCTAssertLessThan(Beat.eyeIgnites, Beat.filigreeStarts)
        XCTAssertLessThan(Beat.filigreeStarts, Beat.titleRises)
        XCTAssertLessThan(Beat.titleRises + Beat.titleLength, Beat.dissolves)
        XCTAssertLessThanOrEqual(Beat.dissolves + Beat.dissolveLength, 4.0)
    }

    /// Renders the 4 Awakening beats on a real UIWindow so the Metal shader output can be verified
    /// both numerically (progressive warm luminance) and visually in snapshots.
    func testPictureTheAwakeningBeats() throws {
        let beats: [(TimeInterval, String)] = [
            (0.45, "zz-opening-1-eye"),
            (1.25, "zz-opening-2-filigree"),
            (2.65, "zz-opening-3-awakening"),
            (3.15, "zz-opening-4-settled"),
        ]
        var luminances: [Double] = []
        for (seconds, name) in beats {
            let window = try show(GildedKnightOpening(frozenAt: seconds), wait: 0.4)
            defer { window.isHidden = true }
            let image = try capture(window, named: name)
            luminances.append(meanWarmLuminance(of: image))
        }
        XCTAssertEqual(luminances.count, 4)
        XCTAssertGreaterThan(luminances[0], 0.0005, "Eye ignition at 0.45s should already emit warm amber light")
        XCTAssertGreaterThan(luminances[1], luminances[0], "Filigree trace at 1.25s should exceed 0.45s eye-only luminance")
        XCTAssertGreaterThan(luminances[2], luminances[1], "Full knight + title at 2.65s should exceed 1.25s")
        XCTAssertGreaterThan(luminances[3], luminances[1], "Settled hold at 3.15s should stay brightly illuminated")
    }

    private func show(_ view: some View, wait: TimeInterval) throws -> UIWindow {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        RunLoop.main.run(until: Date().addingTimeInterval(wait))
        return window
    }

    private func capture(_ window: UIWindow, named name: String) throws -> UIImage {
        window.layoutIfNeeded()
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], let data = image.pngData() {
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
        return image
    }

    private func meanWarmLuminance(of image: UIImage) -> Double {
        guard let cg = image.cgImage else { return 0 }
        let width = 64
        let height = 128
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        guard let ctx = CGContext(
            data: &bytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return 0 }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
        var sum = 0.0
        for i in stride(from: 0, to: bytes.count, by: 4) {
            let r = Double(bytes[i]) / 255.0
            let g = Double(bytes[i + 1]) / 255.0
            let b = Double(bytes[i + 2]) / 255.0
            sum += 0.45 * r + 0.40 * g + 0.15 * b
        }
        return sum / Double(width * height)
    }
}
