import XCTest

/// Films the living painting in the real app: a short game with every move tapped in, in which both
/// players' hands move the real pieces on the little table.
///
/// By hand only: run the workflow "iOS build and tests" with `only` naming the films wanted, like
/// "LivingPaintingFilmTests/testTheCub LivingPaintingFilmTests/testTheBerserker". Everywhere else
/// these tests are skipped.
///
/// A test Mac draws the scene a few times a second. So the game is played sixteen times slower than
/// life (`PuppetPace` in the app), `scripts/broadcast/puppet/film.sh` records the simulator's screen
/// from this test's "roll" to its "cut", and runs the film as much faster afterwards. Every look at
/// the screen stops the app for a moment: the scene waits then (`PuppetClock`) and the wait is cut
/// out of the film, but the test looks only while both hands are home all the same.
final class LivingPaintingFilmTests: TapTestCase {
    /// The scene's seconds in one of the Mac's.
    private static let pace = 0.0625
    /// Where the camera and this test leave each other word. Nil when nobody is filming.
    private let folder = ProcessInfo.processInfo.environment["FILMS"]

    override func setUpWithError() throws {
        try super.setUpWithError()
        guard folder != nil else { throw XCTSkip("Filmed by hand only: run the workflow with this test's name") }
        executionTimeAllowance = 2_400
    }

    override func tearDown() {
        // The tests after this one find the phone upright.
        if folder != nil { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    func testTheApprentice() { film("apprentice") }
    func testTheCub() { film("cub") }
    func testTheHunter() { film("hunter") }
    func testTheBerserker() { film("berserker") }
    func testLionheart() { film("lionheart") }
    func testTheAshenKing() { film("masters") }

    /// He castles: his hand sets the king down and goes back for the rook, and the big board's rook waits for it.
    /// Your rook takes his knight, and there is hardly another answer.
    func testTheAshenKingCastles() {
        film("masters", after: "e2e4-e7e5-g1f3-b8c6-f1b5-g8f6-e1g1-f6e4-f1e1-e4d6-f3e5-f8e7-b5f1-c6e5",
             showing: "e5, black Knight", turns: [[("e1", "e5")], [("d2", "d4"), ("b1", "c3")]])
    }

    /// The game ends, and both show what they feel. You mate him with your queen: his hand lays his king down, he
    /// hangs his head or hides his face, and your knight grins.
    func testTheApprenticeIsBeaten() { filmYourWin("apprentice") }
    func testTheCubIsBeaten() { filmYourWin("cub") }
    func testTheHunterIsBeaten() { filmYourWin("hunter") }
    func testTheBerserkerIsBeaten() { filmYourWin("berserker") }
    func testLionheartIsBeaten() { filmYourWin("lionheart") }
    func testTheAshenKingIsBeaten() { filmYourWin("masters") }

    private func filmYourWin(_ rival: String) {
        film(rival, after: "e2e4-e7e5-d1h5-b8c6-f1c4-g8f6", showing: "f6, black Knight", turns: [[("h5", "f7")]], ends: .byYou)
    }

    /// The other way: you open the door, and he mates you with his queen. He laughs, cheers or raises his fist, and
    /// the Ashen King's dragons breathe fire.
    func testTheApprenticeWins() { filmHisWin("apprentice") }
    func testTheCubWins() { filmHisWin("cub") }
    func testTheHunterWins() { filmHisWin("hunter") }
    func testTheBerserkerWins() { filmHisWin("berserker") }
    func testLionheartWins() { filmHisWin("lionheart") }
    func testTheAshenKingWins() { filmHisWin("masters") }

    /// So odd an opening that no book of real games knows it: he looks for his move himself, and a mate in one is
    /// found by every rival, even by the Apprentice.
    private func filmHisWin(_ rival: String) {
        film(rival, after: "a2a3-a7a6-h2h3-h7h6-f2f3-e7e5", showing: "e5, black Pawn", turns: [[("g2", "g4")]], ends: .byHim)
    }

    private func film(_ rival: String) {
        // A move each, and a pawn of his for you to take. What you play then depends a little on his answers:
        // each time the first of these that the rules allow.
        film(rival, after: "e2e4-d7d5", showing: "d5, black Pawn", turns: [
            [("e4", "d5")],
            [("g1", "f3"), ("f1", "e2"), ("b1", "c3")],
            [("f1", "e2"), ("b1", "c3"), ("d2", "d4")],
            [("e1", "g1"), ("b1", "c3"), ("d2", "d4")],
            [("b1", "c3"), ("d2", "d4"), ("a2", "a3"), ("h2", "h3")],
        ])
    }

    /// Whose move ends the game: your last one, or his answer to it.
    private enum End { case byYou, byHim }

    /// Films a game that goes on after these moves, with that piece of his on the board.
    /// - Parameter ends: nil when it isn't over yet at the film's end.
    private func film(_ rival: String, after moves: String, showing piece: String, turns: [[(from: String, to: String)]], ends: End? = nil) {
        launch(["-showcase", "game", "-showcase3D", "YES", "-showcaseRival", rival, "-showcaseClock", "none",
                "-showcaseMoves", moves, "-showcaseDNA", "YES", "-showcaseArmy", "fresh", "-showcaseHints", "NO",
                "-livingPaintingsPace", "\(Self.pace)"])
        see("The game is not on the screen") { $0.last(piece) != nil }
        XCUIDevice.shared.orientation = .landscapeLeft
        see("On its side the phone does not show the rival's hall as a living painting") {
            $0.screen.width > $0.screen.height && $0.last(identifier: "broadcast-challenger-living") != nil
        }
        // It fades in over the still plate, and its weather takes one of the scene's seconds to come.
        wait(1)

        let name = "\(rival)-\(Int(Date().timeIntervalSince1970))"
        // Whatever happens from here on, the recording ends.
        addTeardownBlock { [self] in _ = camera(name, "cut", hears: "done", within: 180) }
        guard camera(name, "roll", hears: "rolling", within: 90) else { return fail("The recording never started") }
        wait(1.2)
        for (played, moves) in turns.enumerated() {
            guard let before = glimpse({ self.blackPieces($0) }) else { return fail("The board can't be read") }
            guard let move = play(moves) else {
                // A strong rival gives check now and then, and none of these gets you out of it. A film
                // of three moves each is long enough.
                if played >= 3 { break }
                return fail("None of \(moves) could be played")
            }
            print("TAPNOTE film \(name): \(move.from) to \(move.to), \(stamp())")
            // Your challenger's hand goes out and comes home, and his goes out as yours lets go: almost
            // seven seconds in all when both take something.
            wait(7.5)
            if ends == .byYou, played == turns.count - 1 { break }
            // His pieces but for the one you may have taken stand as before until he has moved.
            let left = before.filter { !$0.hasPrefix("\(move.to), ") }
            guard glimpse(for: 480, { self.blackPieces($0) == left ? nil : true }) != nil else {
                return fail("He never answered \(move.from) to \(move.to)")
            }
        }
        // Both hands are home, and both players sit a moment longer. When it is over, one sees how they take it.
        wait(ends == nil ? 1.5 : ends == .byYou ? 4 : 9)
        print("TAPNOTE film \(name): the end, \(stamp())")
        if ends != nil {
            let mark = glimpse(for: 30) { look in look.things.last { $0.identifier.hasPrefix("broadcast-rival") } }
            print("TAPNOTE film \(name): \(mark?.identifier ?? "no word of what he feels")")
        }
    }

    /// Plays the first of these moves that the rules allow: a touch on the piece, and one on the
    /// square it is offered.
    private func play(_ moves: [(from: String, to: String)]) -> (from: String, to: String)? {
        for move in moves {
            guard let piece = glimpse(for: 30, { $0.last(startingWith: "\(move.from), white ") }) else { continue }
            // CI's simulator loses a touch now and then (`press`).
            for _ in 0..<2 {
                touch(piece, move.from)
                let offered = glimpse(for: 12) { look in
                    look.things.last { $0.label.hasPrefix("\(move.to), ") && ($0.label.hasSuffix("move here") || $0.label.hasSuffix("capture")) }
                }
                guard let offered else { continue }
                touch(offered, move.to)
                return move
            }
        }
        return nil
    }

    /// Where his pieces stand, as the squares say it: it changes when he has moved.
    private func blackPieces(_ look: Look) -> [String] {
        look.things.map(\.label).filter { $0.contains(", black ") }.sorted()
    }

    /// Lets so many of the scene's own seconds pass.
    private func wait(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds / Self.pace) }

    /// Leaves word for whoever records the screen, and waits for the answer.
    private func camera(_ name: String, _ word: String, hears answer: String, within patience: TimeInterval) -> Bool {
        guard let folder else { return false }
        _ = FileManager.default.createFile(atPath: "\(folder)/\(name).\(word)", contents: Data("\(Self.pace)\n".utf8))
        let deadline = Date().addingTimeInterval(patience)
        while Date() < deadline {
            if FileManager.default.fileExists(atPath: "\(folder)/\(name).\(answer)") {
                print("TAPNOTE film \(name): \(answer), \(stamp())")
                return true
            }
            Thread.sleep(forTimeInterval: 0.2)
        }
        print("TAPNOTE film \(name): no answer to \(word), \(stamp())")
        return false
    }

    private func stamp() -> String { String(format: "%.2f", Date().timeIntervalSince1970) }
}
