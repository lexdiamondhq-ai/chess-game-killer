import SceneKit
import SwiftUI
import UIKit
import XCTest
@testable import ChessGameKiller

/// TEMPORARY, never merged: the board on black and on white, to lay it over the preview film, and
/// each scene's corners with Hints off.
@MainActor
final class PreviewLayersTests: XCTestCase {
    private let phone = CGSize(width: 874, height: 402)

    func testLayers() throws {
        let defaults = UserDefaults.standard
        let keys = ["boardTheme", "sculpted3D", "matchRival", BoardTilt.storageKey, "showBestMoves", "hintsHidden"]
        let saved = keys.map { defaults.object(forKey: $0) }
        defer { for (key, value) in zip(keys, saved) { defaults.set(value, forKey: key) } }
        defaults.set(BoardTheme.ID.gilded.rawValue, forKey: "boardTheme")
        defaults.set(true, forKey: "sculpted3D")
        defaults.set(false, forKey: "matchRival")
        defaults.set(BoardTilt.tilted.rawValue, forKey: BoardTilt.storageKey)
        defaults.set(false, forKey: "hintsHidden")

        let states: [(name: String, more: [String], hint: String?, level: MatchController.Level)] = [
            ("board", [], nil, .club), ("hint", [], "c4d5", .club), ("took", ["c4d5"], nil, .club),
            ("answered", ["c4d5", "d8d5"], nil, .club), ("king", [], nil, .grandmaster), ("kingtook", ["c4d5"], nil, .grandmaster),
        ]
        for state in states {
            defaults.set(state.hint != nil, forKey: "showBestMoves")
            for (back, color) in [("black", Color.black), ("white", Color.white)] {
                let game = try self.match(state.level, state.more, hint: state.hint)
                try picture(board(game, on: color), "layer-\(state.name)-\(back)")
            }
        }
        defaults.set(false, forKey: "showBestMoves")
        for level in MatchController.Level.allCases {
            try picture(BroadcastView(match: match(level, [], hint: nil), theme: .named(.gilded)), "layer-full-\(XCTUnwrap(BroadcastHall(level)).rawValue)")
        }
        defaults.set(true, forKey: "showBestMoves")
        try picture(BroadcastView(match: match(.club, [], hint: "c4d5"), theme: .named(.gilded)), "layer-full-lit")
    }

    private func match(_ level: MatchController.Level, _ more: [String], hint: String?) throws -> MatchController {
        let ahead = GameModel()
        for move in Showcase.moves { XCTAssertTrue(ahead.playEngineMove(move)) }
        let engine = FakeEngine(scripted: hint.map { [ahead.fen: [EngineLine(moves: [$0], evaluation: .centipawns(80))]] } ?? [:])
        let match = MatchController(engine: hint == nil ? nil : engine, sounds: nil)
        match.start(MatchController.Setup(level: level, timeControl: .unlimited))
        for move in Showcase.moves + more { _ = match.game.playEngineMove(move) }
        return match
    }

    private func board(_ match: MatchController, on color: Color) throws -> some View {
        let hall = try XCTUnwrap(BroadcastHall(match.setup.level)), layout = BroadcastLayout(size: phone, hall: hall)
        let theme = BoardTheme.named(.gilded)
        let frame = layout.boardFrame(aspect: BoardView.aspect(theme, setting: true, framing: BoardTilt.tilted.framing))
        return ZStack(alignment: .topLeading) {
            color
            BoardView(match: match, theme: theme, framing: BoardTilt.tilted.framing, floating: true)
                .frame(width: frame.width, height: frame.height)
                .offset(x: frame.minX, y: frame.minY)
            BroadcastHintWords(match: match)
                .frame(width: phone.width)
                .offset(x: frame.midX - phone.width / 2, y: frame.maxY + 8)
        }
        .frame(width: phone.width, height: phone.height)
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .tint(.white)
    }

    private func picture(_ view: some View, _ name: String) throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: phone)
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        RunLoop.main.run(until: Date().addingTimeInterval(4))
        window.layoutIfNeeded()
        let covers = Self.sceneViews(in: window).map { view in
            let cover = UIImageView(image: view.snapshot())
            cover.frame = view.bounds
            view.addSubview(cover)
            return cover
        }
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        covers.forEach { $0.removeFromSuperview() }
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], let data = image.pngData() {
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
        window.isHidden = true
    }

    private static func sceneViews(in view: UIView) -> [SCNView] {
        ((view as? SCNView).map { [$0] } ?? []) + view.subviews.flatMap { sceneViews(in: $0) }
    }
}
