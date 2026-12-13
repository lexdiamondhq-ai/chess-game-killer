import SwiftUI
import XCTest
@testable import ChessGameKiller

/// Verifies the shared Dark Obsidian & Smoked Liquid Glass design tokens.
final class DesignTokensTests: XCTestCase {

    func testDarkObsidianIsDefaultAppearanceMode() {
        XCTAssertEqual(HomeToneMode.defaultMode, .dark)
        XCTAssertEqual(HomeToneMode.defaultMode.scheme, .dark)
        XCTAssertEqual(HomeToneMode.light.scheme, .light)
        XCTAssertEqual(HomeToneMode.middle.scheme, .light)
    }

    func testPolishReservesGlowAndWeightForLitEdges() {
        XCTAssertGreaterThan(Polish.edgeWidth(.lit), Polish.edgeWidth(.card))
        XCTAssertGreaterThan(Polish.edgeWidth(.lit), Polish.edgeWidth(.glass))
        XCTAssertGreaterThan(Polish.edgeWidth(.card), Polish.edgeWidth(.pill))
        XCTAssertGreaterThan(Polish.edgeGlow(.lit, dark: true), 0)
        XCTAssertGreaterThan(Polish.edgeGlow(.lit, dark: false), 0)
        XCTAssertEqual(Polish.edgeGlow(.card, dark: true), 0)
        XCTAssertEqual(Polish.edgeGlow(.glass, dark: true), 0)
        XCTAssertEqual(Polish.edgeGlow(.pill, dark: false), 0)
        XCTAssertEqual(Polish.edgeGlow(.well, dark: true), 0)
    }

    /// A card's rim is a whole number of screen pixels: three quarters of a point was two and a
    /// quarter pixels on a 3x phone, and the odd quarter drew soft (crisp and color check, 2026-12-13).
    func testThinEdgesLandOnWholePixels() {
        XCTAssertEqual(Polish.snapped(0.75, scale: 3), 2.0 / 3.0, accuracy: 0.0001)
        XCTAssertEqual(Polish.snapped(0.6, scale: 3), 2.0 / 3.0, accuracy: 0.0001)
        XCTAssertEqual(Polish.snapped(1.15, scale: 3), 1, accuracy: 0.0001)
        XCTAssertEqual(Polish.snapped(0.75, scale: 2), 1, accuracy: 0.0001)
        XCTAssertEqual(Polish.snapped(0.1, scale: 3), 1.0 / 3.0, accuracy: 0.0001, "Never thinner than one pixel")
        XCTAssertEqual(Polish.snapped(0.75, scale: 0), 1, accuracy: 0.0001, "A missing scale counts as 1x")
    }

    func testAllToneModesPreserveExpectedColorScheme() {
        for look in SculptedLook.all {
            let dark = HomeTone.of(look, mode: .dark)
            let middle = HomeTone.of(look, mode: .middle)
            let light = HomeTone.of(look, mode: .light)
            XCTAssertEqual(dark.scheme, .dark)
            XCTAssertEqual(middle.scheme, .light)
            XCTAssertEqual(light.scheme, .light)
            XCTAssertEqual(dark.mode, .dark)
            XCTAssertEqual(middle.mode, .middle)
            XCTAssertEqual(light.mode, .light)
        }
    }
}
