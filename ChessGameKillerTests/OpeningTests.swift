import AVFoundation
import SwiftUI
import UIKit
import XCTest
@testable import ChessGameKiller

/// The opening as the app starts: "Kintsugi Resonance" (Alex's pick, 2026-12-14). "Beauty of Chess"
/// gathers dead-center in two-tone ivory & champagne dots and lifts gently into its middle-band
/// crown while the Obsidian Kintsugi knight glides vertically down the precision spine through it,
/// shedding gold dust and igniting molten-gold seams and radial floor micro-sparks on impact (3.7 s).
@MainActor
final class OpeningTests: XCTestCase {
    /// The falling knight and its aligned kintsugi veins overlay are in the app, with transparency, sharp at 3x.
    func testTheKnightIsInTheApp() throws {
        let image = try XCTUnwrap(UIImage(named: GildedKnightOpening.knightImageName), "the opening knight is missing")
        let cg = try XCTUnwrap(image.cgImage)
        XCTAssertGreaterThanOrEqual(cg.height, 1200, "the big knight should be sharp at 3x")
        let alpha = cg.alphaInfo
        XCTAssertTrue(
            alpha == .premultipliedFirst || alpha == .premultipliedLast || alpha == .first || alpha == .last,
            "the knight should carry an alpha channel, got \(alpha.rawValue)"
        )

        let veins = try XCTUnwrap(UIImage(named: GildedKnightOpening.knightVeinsImageName), "the kintsugi veins overlay is missing")
        let veinsCG = try XCTUnwrap(veins.cgImage)
        XCTAssertEqual(veinsCG.width, cg.width, "veins width should match opening knight")
        XCTAssertEqual(veinsCG.height, cg.height, "veins height should match opening knight")
        let veinsAlpha = veinsCG.alphaInfo
        XCTAssertTrue(
            veinsAlpha == .premultipliedFirst || veinsAlpha == .premultipliedLast || veinsAlpha == .first || veinsAlpha == .last,
            "the kintsugi veins overlay should carry an alpha channel, got \(veinsAlpha.rawValue)"
        )
    }

    /// The opening sound (temple bell + strings swelling into the landing) covers the whole opening.
    func testTheOpeningSoundIsInTheApp() async throws {
        let url = try XCTUnwrap(GildedKnightOpening.audioURL, "opening-drop.mp3 is missing from the app")
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.loadTracks(withMediaType: .audio)
        XCTAssertFalse(tracks.isEmpty, "opening-drop.mp3 has lost its sound")
        let seconds = try await asset.load(.duration).seconds
        typealias Beat = GildedKnightOpening.Beat
        XCTAssertGreaterThanOrEqual(seconds, Beat.dissolves + Beat.dissolveLength - 0.05)
    }

    /// The title's two faces are in the app (the dots are drawn from them).
    func testTheTitleFontsAreInTheApp() {
        XCTAssertNotNil(UIFont(name: GildedKnightOpening.titleFont, size: 20))
        XCTAssertNotNil(UIFont(name: GildedKnightOpening.titleItalicFont, size: 20))
    }

    /// The beats stay in order and the opening finishes within 4 seconds.
    func testTheBeats() {
        typealias Beat = GildedKnightOpening.Beat
        XCTAssertLessThanOrEqual(Beat.wordsGather + Beat.wordsLength, Beat.fallStarts)
        XCTAssertLessThan(Beat.fallStarts, Beat.lands)
        XCTAssertLessThan(Beat.lands, Beat.dissolves)
        XCTAssertLessThanOrEqual(Beat.dissolves + Beat.dissolveLength, 4.0)
    }

    /// The words become thousands of dots, every dot is back home once the knight has landed,
    /// and the dots near the knight are pushed out of place while it passes through the words.
    func testTheDotsBulgeAndComeHome() {
        let field = GoldDustField(size: CGSize(width: 393, height: 852))
        XCTAssertGreaterThan(field.count, 1000, "the title should be made of many dots")
        typealias Beat = GildedKnightOpening.Beat
        // Mid-fall, the knight is inside the words: some dots are well away from home.
        let midFrame = field.frameIndex(at: Beat.fallStarts + (Beat.lands - Beat.fallStarts) * 0.62)
        var moved = 0
        for i in 0..<field.count {
            let (x, y, _) = field.position(i, frame: midFrame)
            if abs(x - field.homeX[i]) + abs(y - field.homeY[i]) > 4 { moved += 1 }
        }
        XCTAssertGreaterThan(moved, 50, "the glass should push dots out of place as the knight passes")
        // Settled: every dot is home.
        let settled = Beat.dissolves + 0.2
        XCTAssertNil(field.frameIndex(at: settled))
        let (x, y, s) = field.position(0, frame: field.frameIndex(at: settled))
        XCTAssertEqual(x, field.homeX[0])
        XCTAssertEqual(y, field.homeY[0])
        XCTAssertEqual(s, 1)
        // Gold dust trails the knight while it falls, and is gone once it has settled.
        var specks = 0
        field.forEachDust(at: 1.6) { _, _, _, _ in specks += 1 }
        XCTAssertGreaterThan(specks, 100, "the knight should shed gold dust as it falls")
        var late = 0
        field.forEachDust(at: Beat.lands + 0.3 + GoldDustField.dustLife + 0.05) { _, _, _, _ in late += 1 }
        XCTAssertEqual(late, 0, "the last dust should fade out after the knight settles")
    }

    /// Pictures the beats on a real window (in the CI logs) and checks the picture brightens as the
    /// words gather and the knight arrives.
    func testPictureTheOpeningBeats() throws {
        let beats: [(TimeInterval, String)] = [
            (0.35, "zz-opening-1-words-gather"),
            (1.30, "zz-opening-2-through-the-words"),
            (2.50, "zz-opening-3-settles"),
            (3.10, "zz-opening-4-settled"),
        ]
        var luminances: [Double] = []
        for (seconds, name) in beats {
            let window = try show(GildedKnightOpening(frozenAt: seconds), wait: 0.4)
            defer { window.isHidden = true }
            let image = try capture(window, named: name)
            luminances.append(meanWarmLuminance(of: image))
        }
        XCTAssertEqual(luminances.count, 4)
        XCTAssertGreaterThan(luminances[0], 0.0005, "gold dots should already show at 0.35s")
        XCTAssertGreaterThan(luminances[1], luminances[0], "words + falling knight should outshine the first dots")
        XCTAssertGreaterThan(luminances[3], luminances[0], "the settled picture should stay bright")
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
