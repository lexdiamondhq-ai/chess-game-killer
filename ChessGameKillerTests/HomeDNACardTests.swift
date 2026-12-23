import SwiftUI
import UIKit
import XCTest
@testable import ChessGameKiller

/// Home's Chess DNA card with the strands round the knight (Alex, 2026-12-22): the scores it says,
/// how the strands climb while a new player's games are read, that the strands stay off the words
/// on every phone, and that the knight's picture really is drawn. The pictures of the whole card
/// are in `HomeSnapshotTests.testTheChessDNACardOnHome`.
@MainActor
final class HomeDNACardTests: XCTestCase {
    /// The card's width on every iPhone the app runs on: the screen less 16 points a side.
    private let widths: [CGFloat] = [288, 343, 358, 361, 370, 380, 398, 408]

    func testAScoreIsNeverZeroOrAHundred() {
        XCTAssertEqual(HomeAuroraDNA.score(0), 1)
        XCTAssertEqual(HomeAuroraDNA.score(0.19), 19)
        XCTAssertEqual(HomeAuroraDNA.score(0.426), 43)
        XCTAssertEqual(HomeAuroraDNA.score(1), 99)
    }

    /// The strands stand half way up before the first game, and every game read adds a step. Only a
    /// named style brings them to the top.
    func testEveryGameReadAddsAStep() {
        let all: Int = DNAHelix.steps.count, needed: Int = ChessDNA.gamesForStyle
        XCTAssertEqual(HomeAuroraDNA.grown(games: 0, named: false), 0.55, accuracy: 0.01)
        for games in 0..<needed {
            XCTAssertEqual(HomeAuroraDNA.grown(games: games, named: false), DNAHelix.grown(steps: all - needed + games),
                           "After \(games) games")
        }
        // Games enough, but too few long ones for a name: the last step still waits.
        XCTAssertEqual(HomeAuroraDNA.grown(games: 40, named: false), DNAHelix.grown(steps: all - 1))
        XCTAssertEqual(HomeAuroraDNA.grown(games: needed, named: true), 1)
    }

    /// The picture's camera shows 1.8 of the knight's own units from top to bottom, and the strands
    /// reach a little past their radius to each side of him.
    func testTheStrandsStayOffTheWordsAndInsideTheCard() {
        let share: CGFloat = CGFloat(DNAHelix.radius + DNAHelix.thickness) * 2 / 1.8 * 1.006
        for width in widths {
            for height in [DNACardSplit.least, 240, 254, 270, 300] {
                let picture: CGRect = DNACardSplit.picture(width: width, height: height)
                let wordsEnd: CGFloat = DNACardSplit.side + DNACardSplit.column(width) + 4
                let half: CGFloat = picture.height * share / 2
                XCTAssertGreaterThan(picture.midX - half - wordsEnd, 10, "\(width) wide, \(height) tall: too near the words")
                XCTAssertGreaterThan(width - picture.midX - half, 10, "\(width) wide, \(height) tall: too near the edge")
                XCTAssertGreaterThanOrEqual(picture.minY, 0)
                XCTAssertLessThanOrEqual(picture.maxY, height)
            }
        }
    }

    /// On Alex's own phone he stands as tall as in the picture Alex picked, and never tiny.
    func testTheKnightStaysBigEnough() {
        XCTAssertEqual(DNACardSplit.picture(width: 370, height: 254).height, 250, accuracy: 2)
        for width in widths {
            XCTAssertGreaterThan(DNACardSplit.picture(width: width, height: 260).height, 165, "\(width) wide")
        }
    }

    /// The card keeps about the same height for every style and on every phone, so it always fits
    /// on the screen between the page's heading and the bar.
    func testTheCardStaysACard() throws {
        let sample = TrainSample(settled: true)
        let read = ChessDNA.make(games: sample.vault.games, puzzleStats: sample.puzzles.themeStats,
                                 puzzlesPlayed: sample.puzzles.progress.played)
        for width in widths {
            for style in ChessDNA.Style.allCases {
                let card = HomeAuroraDNA(dna: read.dressed(as: style), palette: HomeAuroraPalette(mode: .middle), action: {})
                    .frame(width: width)
                let size: CGSize = UIHostingController(rootView: card).sizeThatFits(in: CGSize(width: width, height: 2000))
                XCTAssertEqual(size.width, width, accuracy: 0.5)
                XCTAssertGreaterThan(size.height, 330, "\(style.title), \(width) wide")
                XCTAssertLessThan(size.height, 440, "\(style.title), \(width) wide")
            }
        }
    }

    /// He is really drawn; new players' strands stop part of the way up; and the weapon's step is
    /// green and the leak's orange only when there is one.
    func testTheKnightAndHisStrandsAreDrawn() throws {
        try XCTSkipUnless(SculptedAssets.shared.isLoaded)
        let size = CGSize(width: 180, height: 250)
        func count(_ strands: DNAStrands, _ isWanted: (Pixel) -> Bool) throws -> Int {
            let still = try XCTUnwrap(DNAKnightScene.still(strands, size: size, scale: 2))
            XCTAssertEqual(still.size.width, size.width, accuracy: 1)
            return try Self.pixels(of: still).filter(isWanted).count
        }
        func solid(_ pixel: Pixel) -> Bool { pixel.a > 200 }
        func green(_ pixel: Pixel) -> Bool { pixel.g > 110 && pixel.g > pixel.r + 40 && pixel.g > pixel.b + 25 }
        func orange(_ pixel: Pixel) -> Bool { pixel.r > 190 && pixel.r > pixel.g + 70 && pixel.g > pixel.b + 15 }

        let whole: Int = try count(DNAStrands(), solid)
        let part: Int = try count(DNAStrands(grown: 0.4, weapon: false, leak: false), solid)
        // 180 by 250 points at 2x is 180,000 pixels: he and his strands fill a good part of it.
        XCTAssertGreaterThan(whole, 25_000)
        XCTAssertLessThan(whole, 110_000)
        XCTAssertGreaterThan(part, 15_000)
        XCTAssertGreaterThan(whole - part, 3_000, "The strands should reach much less far at two fifths of the way")

        let plain = DNAStrands(weapon: false, leak: false)
        XCTAssertGreaterThan(try count(DNAStrands(), green), try count(plain, green) + 60)
        XCTAssertGreaterThan(try count(DNAStrands(), orange), try count(plain, orange) + 60)
    }

    /// The card itself shows him. The first version asked for his picture from a view that was not
    /// there yet, so everything above passed and the place where he stands stayed empty.
    func testTheCardShowsHim() throws {
        try XCTSkipUnless(SculptedAssets.shared.isLoaded)
        let sample = TrainSample(settled: true)
        let read = ChessDNA.make(games: sample.vault.games, puzzleStats: sample.puzzles.themeStats,
                                 puzzlesPlayed: sample.puzzles.progress.played)
        for (name, dna) in [("a named style", read.dressed(as: .builder)), ("five games in", read.dressed(as: nil, games: 5))] {
            let card = HomeAuroraDNA(dna: dna, palette: HomeAuroraPalette(mode: .middle), action: {})
                .frame(width: 370)
            let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
            let window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 402, height: 480)
            window.rootViewController = UIHostingController(rootView: card)
            window.makeKeyAndVisible()
            RunLoop.main.run(until: Date().addingTimeInterval(1.5))
            window.layoutIfNeeded()
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            window.isHidden = true
            // Nothing on the card is as red as the ruby strand, not even the Leak box. Whole, the
            // strand covers some 2,000 of these points.
            let ruby: Int = try Self.pixels(of: image).filter { $0.r > 110 && $0.r > 2 * $0.g + 20 && $0.r > $0.b + 50 }.count
            XCTAssertGreaterThan(ruby, 300, "\(name): no ruby strand round the knight")
        }
    }

    /// He turns only while he can be seen, and the strands wait to climb until they can be seen
    /// well: the bar over the page's foot hides its last strip.
    func testHeKnowsWhenHeIsInSight() {
        let picture = CGSize(width: 180, height: 250)
        func sight(_ top: CGFloat) -> DNAKnight.Sight {
            // A page 760 points tall on the screen, the picture's top `top` points down it.
            DNAKnight.Sight(picture, window: CGRect(x: -190, y: -top, width: 402, height: 760))
        }
        XCTAssertEqual(sight(300), .well)
        XCTAssertEqual(sight(-100), .well)
        XCTAssertEqual(sight(600), .partly, "Its lower half is still under the bar")
        XCTAssertEqual(sight(-200), .partly)
        XCTAssertEqual(sight(760), .out)
        XCTAssertEqual(sight(-250), .out)
        XCTAssertEqual(DNAKnight.Sight(picture, window: nil), .well, "On a page that doesn't scroll")
    }

    private struct Pixel {
        let r: Int, g: Int, b: Int, a: Int
    }

    private static func pixels(of image: UIImage) throws -> [Pixel] {
        let picture: CGImage = try XCTUnwrap(image.cgImage)
        let width: Int = picture.width, height: Int = picture.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        try bytes.withUnsafeMutableBytes { memory in
            let context = try XCTUnwrap(CGContext(data: memory.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                                  bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return stride(from: 0, to: bytes.count, by: 4).map { (at: Int) -> Pixel in
            Pixel(r: Int(bytes[at]), g: Int(bytes[at + 1]), b: Int(bytes[at + 2]), a: Int(bytes[at + 3]))
        }
    }
}

extension ChessDNA {
    /// The same player under another style's name, or with none yet, and with other words for the
    /// weapon: for looking at every card.
    func dressed(as style: Style?, games: Int? = nil, weapon: String? = nil) -> ChessDNA {
        let shown: Weapon? = weapon.map { Weapon(title: $0, detail: "", symbol: "crown.fill", theme: "") } ?? self.weapon
        return ChessDNA(
            gamesRead: games ?? gamesRead,
            gamesCounted: games ?? gamesCounted,
            gamesImported: gamesImported,
            puzzlesRead: puzzlesRead,
            style: style,
            traits: traits,
            report: report,
            strengths: strengths,
            weapon: shown,
            openings: openings,
            picks: picks,
            trends: trends,
            accuracyTrend: accuracyTrend
        )
    }
}
