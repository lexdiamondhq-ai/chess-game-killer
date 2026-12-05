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
