import SwiftUI
import UIKit
import XCTest
@testable import ChessGameKiller

/// Words must never break in the middle.
///
/// Alex, 2026-11-29: on a phone with larger text, the Trophy Hall showed "Berserke / r" and
/// "Lionhear / t". The layout tests passed because they run at the default text size, where
/// every name fits, and they measure where things sit, not where a word wraps.
///
/// This check measures each word in the app's real font at the biggest text size the label
/// follows, on the narrowest iPhone, and fails if a word could not fit whole on its line even
/// after the shrink the label allows.
final class WordBreakTests: XCTestCase {
    /// The narrowest iPhone the app runs on (iPhone SE, 13 mini), in points.
    private let narrowestPhone: CGFloat = 375

    /// The text size category that matches a SwiftUI Dynamic Type size.
    private func category(_ size: DynamicTypeSize) -> UIContentSizeCategory {
        switch size {
        case .xSmall: return .extraSmall
        case .small: return .small
        case .medium: return .medium
        case .large: return .large
        case .xLarge: return .extraLarge
        case .xxLarge: return .extraExtraLarge
        case .xxxLarge: return .extraExtraExtraLarge
        case .accessibility1: return .accessibilityMedium
        case .accessibility2: return .accessibilityLarge
        case .accessibility3: return .accessibilityExtraLarge
        case .accessibility4: return .accessibilityExtraExtraLarge
        default: return .accessibilityExtraExtraExtraLarge
        }
    }

    private func uiStyle(_ style: Font.TextStyle) -> UIFont.TextStyle {
        switch style {
        case .caption2: return .caption2
        case .caption: return .caption1
        case .footnote: return .footnote
        case .subheadline: return .subheadline
        case .callout: return .callout
        case .headline: return .headline
        case .title3: return .title3
        case .title2: return .title2
        case .title: return .title1
        case .largeTitle: return .largeTitle
        default: return .body
        }
    }

    /// The app's font for a text style and weight, as big as it grows at `size`.
    private func font(_ style: Font.TextStyle, _ weight: Font.Weight, at size: DynamicTypeSize) throws -> UIFont {
        let base = try XCTUnwrap(UIFont(name: AppFont.name(for: weight), size: AppFont.size(for: style)),
                                 "Geist did not load, so the words cannot be measured")
        let traits = UITraitCollection(preferredContentSizeCategory: category(size))
        return UIFontMetrics(forTextStyle: uiStyle(style)).scaledFont(for: base, compatibleWith: traits)
    }

    /// Fails for each word that would not fit `width` whole, even shrunk by `shrink`.
    private func assertEveryWordFits(_ texts: [String], style: Font.TextStyle, weight: Font.Weight,
                                     upTo largest: DynamicTypeSize, shrink: CGFloat, width: CGFloat,
                                     where place: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let font = try font(style, weight, at: largest)
        for text in texts {
            for word in text.split(separator: " ") {
                let wide = ceil((String(word) as NSString).size(withAttributes: [.font: font]).width)
                XCTAssertLessThanOrEqual(wide * shrink, width,
                                         "\(place): \"\(word)\" is \(wide) points wide at the biggest text size; even shrunk it would not fit its \(width) point line, so it would break in the middle",
                                         file: file, line: line)
            }
        }
    }

    /// The Trophy Hall's rival names under the coins.
    func testTrophyHallNamesNeverBreakInsideAWord() throws {
        let names = MatchController.Level.allCases.map(\.rival.shortName)
        XCTAssertEqual(names.count, 5)
        try assertEveryWordFits(names, style: TrophyHallView.nameStyle, weight: TrophyHallView.nameWeight,
                                upTo: TrophyHallView.nameLargestType, shrink: TrophyHallView.nameShrink,
                                width: TrophyHallView.nameColumnWidth(screenWidth: narrowestPhone),
                                where: "Trophy Hall")
    }

    /// Each word of a name gets a line of its own, so a name can only break between words.
    func testTrophyHallSplitsNamesOnlyBetweenWords() {
        XCTAssertEqual(TrophyHallView.nameLines("Berserker"), ["Berserker"])
        XCTAssertEqual(TrophyHallView.nameLines("Lionheart"), ["Lionheart"])
        XCTAssertEqual(TrophyHallView.nameLines("Ashen King"), ["Ashen", "King"])
        // Both lines are always taken, so a long word has no line to wrap onto and shrinks.
        XCTAssertEqual(TrophyHallView.nameText("Berserker"), "Berserker\n\u{00A0}")
        XCTAssertEqual(TrophyHallView.nameText("Ashen King"), "Ashen\nKing")
    }
}
