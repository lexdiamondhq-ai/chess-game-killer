import SwiftUI
import UIKit
import XCTest
@testable import ChessGameKiller

/// The Knight's Move, the opening as the app starts (Alex's pick A, 2026-11-30), pictured frame
/// by frame at iPhone size, so each beat can be checked without a phone: the launch picture,
/// the board rising, the knight in the air, the landing with its ring, and the fade into Home.
/// Saved to SNAPSHOT_DIR as opening-*.png.
@MainActor
final class OpeningSnapshotTests: XCTestCase {
    func testTheKnightsMoveFrameByFrame() throws {
        let beats: [(String, Double)] = [
            ("0-launch", 0), ("1-board", 0.3), ("2-lift", 0.4), ("3-air", 0.5), ("4-corner", 0.58),
            ("5-landed", 0.72), ("6-ring", 0.9), ("7-fading", 1.1), ("8-gone", 1.3),
        ]
        for (name, t) in beats {
            let home = Color(red: 0.93, green: 0.88, blue: 0.80)
            let window = try show(ZStack { home; KnightsMoveOpening(frozenAt: t) })
            try save(window, "opening-\(name)")
            window.isHidden = true
        }
    }

    /// The beats line up: the knight lands as the ring starts, and the picture is fully gone at the end.
    func testTheBeats() {
        typealias Beat = KnightsMoveOpening.Beat
        XCTAssertEqual(Beat.leap.upperBound, Beat.ringSpreads.lowerBound)
        XCTAssertEqual(KnightsMoveOpening.ease(Beat.fadesToHome.upperBound, Beat.fadesToHome, .inOut), 1)
        XCTAssertEqual(KnightsMoveOpening.ease(0, Beat.leap, .inOut), 0)
        XCTAssertLessThanOrEqual(Beat.fadesToHome.upperBound, 1.4, "The opening stays short")
        // The knight ends at the trail's end: two squares up, one across.
        let end = KnightTrail.point(at: 1, leap: KnightsMoveOpening.leap)
        XCTAssertEqual(end.x, KnightsMoveOpening.square)
        XCTAssertEqual(end.y, -2 * KnightsMoveOpening.square)
    }

    private func show(_ view: some View) throws -> UIWindow {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        return window
    }

    private func save(_ window: UIWindow, _ name: String) throws {
        window.layoutIfNeeded()
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], let data = image.pngData() {
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
