import UIKit
import XCTest

/// TEMPORARY, for the screen review of 2026-12-22: walks the real app and photographs every
/// screen, with the frames of what is on it. Never fails: a step that can't be taken is skipped.
/// Removed before the pull request.
class ScreenTour: TapTestCase {
    var tone: String { "dark" }
    var more: [String] { [] }

    private static let folder = "/tmp/tour"

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    private func begin(_ arguments: [String] = []) {
        launch(["-homeTone", tone, "-rooms.filmsSeen", "(trophies, famous, dungeon)"] + arguments + more)
        _ = app.wait(for: .runningForeground, timeout: 30)
        wait(3)
    }

    private func wait(_ seconds: TimeInterval) { Thread.sleep(forTimeInterval: seconds) }

    /// Taps the first match that can be touched, looking down the page for it when asked.
    @discardableResult
    private func step(_ matches: XCUIElementQuery, scrolls: Bool = false, patience: TimeInterval = 6,
                      settle: TimeInterval = 1.6) -> Bool {
        var found = waitTouchable(matches, patience: patience)
        if found == nil, scrolls {
            for _ in 0..<9 {
                slide()
                found = touchable(matches)
                if let near = found, near.frame.midY > app.frame.height * 0.9 { slide(0.3); found = touchable(matches) }
                if found != nil { break }
            }
        }
        guard let found else {
            print("TAPNOTE TOUR missed \(String(describing: matches).prefix(260))")
            return false
        }
        found.tap()
        wait(settle)
        return true
    }

    /// Scrolls the page up by this much of the screen, with no fling.
    private func slide(_ share: CGFloat = 0.6) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.82))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.82 - share))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: XCUIGestureVelocity(rawValue: 500), thenHoldForDuration: 0.12)
        wait(0.7)
    }

    private func toTop() {
        for _ in 0..<5 {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.88))
            from.press(forDuration: 0.03, thenDragTo: to, withVelocity: XCUIGestureVelocity(rawValue: 2500), thenHoldForDuration: 0)
        }
        wait(1)
    }

    /// The page from its top to its end, one picture for each screenful.
    private func pages(_ name: String, _ most: Int) {
        var last: Data?
        for page in 1...most {
            let mark = shoot("\(name)-\(page)")
            if let last, last == mark { return }
            last = mark
            if page < most { slide() }
        }
    }

    /// The screen as the simulator shows it and what is on it, as files the job prints.
    @discardableResult
    private func shoot(_ name: String) -> Data? {
        let shot = XCUIScreen.main.screenshot().image
        let width: CGFloat = 1000
        let landscape = shot.size.width > shot.size.height
        let scale = width / max(landscape ? shot.size.height : shot.size.width, 1)
        let size = CGSize(width: (shot.size.width * scale).rounded(), height: (shot.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let big = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            shot.draw(in: CGRect(origin: .zero, size: size))
        }
        let file = "\(prefix)-\(name)"
        guard let data = big.jpegData(compressionQuality: 0.78) else { return nil }
        do {
            try FileManager.default.createDirectory(atPath: Self.folder, withIntermediateDirectories: true)
            try data.write(to: URL(fileURLWithPath: "\(Self.folder)/\(file).jpg"))
            try tree().write(toFile: "\(Self.folder)/\(file).txt", atomically: true, encoding: .utf8)
        } catch {
            print("TAPSHOT \(file) \(data.base64EncodedString())")
        }
        // A tiny copy of the middle, to tell when a page stopped moving.
        let tiny = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 40), format: format).image { _ in
            shot.draw(in: CGRect(x: 0, y: -6, width: 24, height: 52))
        }
        return tiny.pngData()
    }

    private var prefix: String { "\(tone)\(suffix)" }
    var suffix: String { "" }

    private func tree() -> String {
        guard let root = try? app.snapshot() else { return "" }
        var lines: [String] = []
        func walk(_ node: XCUIElementSnapshot, _ depth: Int) {
            let f = node.frame
            let words = node.label.replacingOccurrences(of: "\n", with: " ")
            if !words.isEmpty || !node.identifier.isEmpty {
                lines.append("\(depth)|\(node.elementType.rawValue)|\(Int(f.minX)),\(Int(f.minY)),\(Int(f.width)),\(Int(f.height))|\(node.identifier)|\(words)")
            }
            node.children.forEach { walk($0, depth + 1) }
        }
        walk(root, 0)
        return lines.joined(separator: "\n")
    }

    private let sample = ["-showcaseDNA", "YES"]

    // MARK: Home

    func test01Home() {
        begin(sample + Self.premium)
        pages("home", 5)
        toTop()
        if step(buttons("homePlayKnight")) { shoot("home-vine"); step(buttons("Close")) }
        if step(buttons("Rooms")) { shoot("home-rooms"); step(buttons("Close")) }
        if step(buttons("You")) { shoot("home-you"); step(buttons("Close")) }
        if step(buttons(startingWith: "Rating ")) { wait(1.5); pages("road", 3) }
    }

    func test02HomeNewPlayer() {
        begin(Self.free)
        pages("homenew", 5)
        toTop()
        if step(buttons("You")) { shoot("homenew-you"); step(buttons("Close")) }
        if step(buttons(startingWith: "Rating ")) { wait(1.5); shoot("homenew-road") }
    }

    func test03HomeGamesUnderWay() {
        begin(sample + ["-showcaseGames", "YES"])
        pages("homegames", 4)
        toTop()
        if step(buttons("You")) {
            shoot("homegames-you")
            if step(buttons(startingWith: "Friends")) { wait(1.5); pages("friends", 2) }
        }
        begin(["-showcaseKept", "YES"])
        shoot("homekept")
    }

    func test04RivalHall() {
        begin(sample + Self.premium)
        if step(buttons("Change the next game"), scrolls: true) { wait(1); pages("options", 4) }
        begin(sample + Self.premium)
        // The picture of the rival up next opens the hall.
        let picture = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'The ' OR label == 'Berserker' OR label == 'Lionheart'"))
        if step(picture, scrolls: true) {
            wait(2); shoot("hall-film")
            step(buttons("Skip"), patience: 2)
            wait(7); shoot("hall")
            if step(buttons(startingWith: "Face "), patience: 8) {
                wait(1.5); shoot("hall-face")
                wait(6); shoot("hall-game")
            }
        }
    }

    // MARK: The castle's rooms

    func test05TrophyHallAndFamousGames() {
        begin(sample)
        if step(buttons("Rooms")), step(buttons("Trophy Hall")) {
            wait(1); pages("trophies", 4)
            step(buttons("Close"))
        }
        if waitTouchable(buttons("Famous Games"), patience: 3) != nil || step(buttons("Rooms")), step(buttons("Famous Games")) {
            wait(1); pages("famous", 3)
            toTop()
            if step(app.buttons.matching(NSPredicate(format: "label CONTAINS ' vs ' OR label CONTAINS 'Morphy' OR label CONTAINS 'Immortal'"))) {
                wait(3); shoot("famous-game")
                step(buttons("Next move"), patience: 3); shoot("famous-game-2")
            }
        }
    }

    func test06Dungeon() {
        begin(sample)
        if step(buttons("Rooms")), step(buttons(endingWith: "Dungeon")) {
            wait(1); pages("dungeon", 3)
            toTop()
            if step(buttons(startingWith: "Enter")) || step(buttons(containing: "cell")) { wait(3); shoot("dungeon-cell") }
        }
    }

    func test07Army() {
        begin(sample + ["-showcaseOpen", "army"])
        wait(1.5); pages("army", 4)
        toTop()
        if step(app.buttons.matching(identifier: "armySquare-queen")) {
            shoot("army-queen")
            if step(app.buttons.matching(identifier: "armyNameplate")) { pages("army-piece", 2) }
        }
        begin(sample + ["-showcaseOpen", "army"])
        if step(anythings("Army settings")) { shoot("army-menu") }
    }

    // MARK: Settings, New game, Premium

    func test08Settings() {
        begin(sample + Self.premium + ["-showcaseOpen", "settings"])
        wait(1); pages("settings", 9)
    }

    func test09SettingsPages() {
        begin(sample + Self.free + ["-showcaseOpen", "settings"])
        if step(buttons(startingWith: "How it works"), scrolls: true) { pages("guide", 5); step(buttons("Settings"), patience: 2) }
        if step(buttons(startingWith: "Licenses"), scrolls: true) { shoot("licenses"); step(buttons("Settings"), patience: 2) }
        if step(buttons(startingWith: "Delete my account"), scrolls: true) { shoot("delete-account") }
    }

    func test10NewGame() {
        begin(sample + Self.premium + ["-showcaseOpen", "newgame"])
        wait(1); pages("newgame", 5)
        // Opened again: a drag down at a sheet's top would close it.
        begin(sample + Self.premium + ["-showcaseOpen", "newgame"])
        if step(buttons("rival-page-row"), scrolls: true) { wait(1); pages("rivalpage", 3) }
        begin(Self.free + ["-showcaseOpen", "newgame"])
        wait(1); pages("newgame-free", 2)
    }

    func test11Premium() {
        begin(Self.free + ["-showcaseOpen", "premium"])
        wait(1.5); pages("premium", 4)
        begin(Self.premium + ["-showcaseOpen", "premium"])
        wait(1); shoot("premium-owned")
    }

    // MARK: A game

    private let game = ["-showcase", "game", "-showcaseClock", "none"]

    func test12Game() {
        begin(game + sample + ["-showcaseRival", "cub"])
        wait(3); shoot("game-3d")
        if step(buttons("Coach")) || step(buttons("Open the coach")) {
            wait(3); shoot("game-coach")
            slide(0.4); shoot("game-coach-2")
            step(buttons("Close the coach"))
        }
        if step(buttons("More")) { shoot("game-menu"); if step(buttons("Resign")) { shoot("game-resign"); step(buttons("Keep playing")) } }
        if step(buttons("Flat")) { wait(1.5); shoot("game-flat"); step(buttons("3D")) }
    }

    func test13GameLandscapeAndKing() {
        begin(game + sample + ["-showcaseRival", "masters", "-showcaseClock", "5+0"])
        wait(3); shoot("game-king")
        XCUIDevice.shared.orientation = .landscapeLeft
        wait(5); shoot("game-king-landscape")
        XCUIDevice.shared.orientation = .portrait
        wait(3)
    }

    func test14GameWon() {
        begin(["-showcase", "game", "-showcase3D", "NO", "-showcaseRival", "cub", "-showcaseClock", "none",
              "-showcaseDNA", "YES", "-showcaseArmy", "fresh", "-showcaseMoves", "e2e4-e7e5-d1h5-b8c6-f1c4-g8f6"])
        for square in ["h5,", "f7,"] {
            let found = buttons(startingWith: square).firstMatch
            guard found.waitForExistence(timeout: 20) else { return }
            found.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        shoot("won-1"); wait(1); shoot("won-2"); wait(8); shoot("won-3"); wait(4)
        slide(0.35); shoot("won-4"); slide(0.35); shoot("won-5")
    }

    // MARK: Analyze

    func test15Analyze() {
        begin(sample + ["-showcaseOpen", "analyze"])
        wait(1); shoot("analyze")
        if step(buttons(startingWith: "Set up position"), scrolls: true) {
            shoot("analyze-editor")
            // The back arrow is called Analyze too: the gold one is the last of the two.
            let go = app.buttons.matching(NSPredicate(format: "label == 'Analyze'"))
            if go.count > 0 { go.element(boundBy: go.count - 1).tap(); wait(8); pages("analyze-result", 3) }
        }
        begin(sample + ["-showcaseOpen", "analyze"])
        if step(buttons(startingWith: "Your games"), scrolls: true) { shoot("analyze-games") }
        begin(sample + ["-showcaseOpen", "analyze"])
        if step(buttons(startingWith: "How Analyze works"), scrolls: true) { wait(1); pages("analyze-help", 2) }
    }

    // MARK: Learn

    func test16Learn() {
        begin(sample + Self.free + ["-showcaseOpen", "learn"])
        wait(1); pages("learn", 5)
        toTop()
        if step(anythings("Training settings")) { shoot("learn-menu"); app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.9)).tap(); wait(1) }
        if step(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Your coach'"))) {
            shoot("learn-coach"); app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.9)).tap(); wait(1)
        }
        begin(sample + Self.free + ["-showcaseOpen", "learn"])
        if step(vineCard, scrolls: true) { wait(1); pages("vine", 4) }
    }

    func test17LearnNew() {
        begin(Self.free + ["-showcaseOpen", "learn"])
        wait(1); pages("learnnew", 4)
    }

    private func door(_ name: String, _ arguments: [String]) -> Bool {
        begin(arguments + ["-showcaseOpen", "learn"])
        return step(buttons(startingWith: name + "."), scrolls: true)
    }

    func test18Lessons() {
        guard door("Lessons", sample + Self.premium) else { return }
        pages("lessons", 4)
        toTop()
        if step(buttons(containing: ", lesson"), scrolls: true) {
            wait(4); shoot("lesson-1"); wait(8); shoot("lesson-2"); step(buttons("Close lesson"))
        }
    }

    func test19Session() {
        begin(sample + Self.premium + ["-showcaseOpen", "learn"])
        if step(app.buttons.matching(NSPredicate(format: "label == 'Start' OR label == 'Train more'")), scrolls: true) {
            wait(3); shoot("session-1")
            step(buttons("Skip the lesson"), patience: 4); step(buttons("Let's go"), patience: 4)
            wait(3); shoot("session-2")
            if step(buttons(startingWith: "Show me"), patience: 3) || step(buttons(startingWith: "Hint"), patience: 3) { wait(2); shoot("session-3") }
        }
    }

    func test20Puzzles() {
        guard door("Puzzles", sample + Self.premium) else { return }
        pages("puzzles", 3)
        toTop()
        if step(buttons("Play")) { wait(4); shoot("puzzle-rated"); step(buttons("Close puzzles")) }
        if step(buttons(startingWith: "Puzzle Rush"), scrolls: true) { wait(3); shoot("puzzle-rush"); step(buttons("Close puzzles")) }
        for room in ["Review", "Cycles"] where step(buttons(startingWith: room), scrolls: true) {
            wait(2); shoot("puzzle-\(room.lowercased())"); step(buttons("Close"))
        }
    }

    func test21BlunderShield() {
        guard door("Puzzles", sample + Self.premium + ["-shieldSeconds", "90"]) else { return }
        if step(buttons(startingWith: "Blunder Shield"), scrolls: true) {
            wait(2); shoot("shield-1")
            if step(buttons("Shield move"), patience: 30) { wait(2); shoot("shield-2") }
        }
    }

    func test22Openings() {
        guard door("Openings", sample + Self.premium) else { return }
        pages("openings", 3)
        toTop()
        if step(buttons(startingWith: "Italian Game"), scrolls: true) {
            shoot("opening-family")
            if step(buttons(containing: " · ")) {
                wait(2); pages("opening-line", 2)
                toTop()
                if step(buttons("Test me"), scrolls: true) { wait(2); shoot("opening-test") }
            }
        }
        guard door("Openings", sample + Self.premium) else { return }
        if step(buttons(startingWith: "Every opening"), scrolls: true) { shoot("openings-every") }
    }

    func test23Endgames() {
        guard door("Endgames", sample + Self.premium) else { return }
        pages("endgames", 3)
        toTop()
        if step(buttons("Play")) { wait(3); shoot("endgame") }
    }

    func test24Calculation() {
        guard door("Calculation", sample + Self.premium) else { return }
        pages("calculation", 2)
        toTop()
        for (room, name) in [("Candidate moves", "candidates"), ("See ahead", "ahead"), ("Board scan", "scan"),
                             ("Coordinates", "coordinates")] where step(buttons(startingWith: room), scrolls: true) {
            wait(3); shoot("calc-\(name)"); step(buttons("Close")); toTop()
        }
        if step(buttons(startingWith: "Guess the Move"), scrolls: true) {
            shoot("guess-list")
            if step(buttons(containing: " · as ")) { wait(2); shoot("guess-game") }
        }
    }

    func test25ChessDNA() {
        begin(sample + Self.premium + ["-showcaseOpen", "dna", "-showcaseFull", "YES", "-showcaseMistakes", "YES"])
        wait(1.5); pages("dna", 7)
        toTop()
        if step(buttons(containing: "See your Chess DNA"), scrolls: true) { wait(1.5); pages("dnafull", 6) }
    }

    func test26ChessDNAPages() {
        let dna = sample + Self.premium + ["-showcaseOpen", "dna", "-showcaseFull", "YES"]
        begin(dna)
        if step(buttons(startingWith: "Forks"), scrolls: true) { shoot("dna-forks") }
        begin(dna)
        if step(buttons(startingWith: "Bring in your online games"), scrolls: true) { shoot("dna-import") }
        begin(Self.free + ["-showcaseOpen", "dna"])
        wait(1.5); pages("dnanew", 2)
        begin(sample + Self.free + ["-showcaseOpen", "dna"])
        wait(1.5); pages("dnafree", 3)
    }

    // MARK: Today's Move, your games, people

    func test27TodaysMove() {
        begin(sample + ["-showcaseDaily", "YES"])
        wait(3); shoot("daily")
        if step(buttons("Calendar of past Moves")) { wait(1); shoot("daily-calendar") }
    }

    func test28YourGames() {
        begin(sample + Self.premium + ["-showcaseOpen", "games", "-tourRewind", "YES"])
        wait(4); shoot("games-1")
        if step(buttons(containing: "moments to rewrite"), patience: 20) {
            wait(6); shoot("rewind")
            for _ in 0..<2 { step(buttons("Next move"), patience: 6, settle: 0.8) }
            wait(1); shoot("rewind-moves")
            slide(0.4); shoot("rewind-2"); slide(0.4); shoot("rewind-3")
        }
    }

    /// The longest words a Rewind card has, and the card once its moment is rewritten.
    func test36RewindCard() {
        begin(sample + Self.free + ["-showcaseOpen", "games", "-tourRewind", "YES"])
        guard step(buttons(containing: "moments to rewrite"), patience: 20) else { return }
        wait(6); shoot("card-1")
        if step(buttons(startingWith: "8. Nxh7"), patience: 8) || step(buttons(containing: "Nxh7"), patience: 3) { wait(2); shoot("card-2") }
        if step(buttons("Take it back"), patience: 8) { wait(3); shoot("card-3") }
    }

    /// The rooms scrolled, and the pictures a slow Mac missed the first time.
    func test48Again() {
        begin(sample + ["-tourRoom", "trophies"])
        wait(8); pages("again-trophies", 2)
        begin(sample + ["-tourRoom", "famous"])
        wait(8); pages("again-famous", 3)
        for rival in ["apprentice", "lionheart"] {
            begin(game + sample + ["-showcaseRival", rival, "-showcaseClock", "5+0"])
            wait(8)
            XCUIDevice.shared.orientation = .landscapeLeft
            wait(16); shoot("again-side-\(rival)")
            XCUIDevice.shared.orientation = .portrait
            wait(2)
        }
    }

    func test37NoGames() {
        begin(["-showcaseOpen", "games"])
        wait(1); shoot("games-empty")
    }

    func test29People() {
        begin(sample)
        if step(buttons(startingWith: "Play a friend"), scrolls: true) {
            wait(2); pages("friend", 3)
            toTop()
            if step(buttons(containing: "nline")) { wait(3); pages("online", 2) }
        }
    }

    func test30Welcome() {
        for page in 0..<4 {
            begin(["-showcaseWelcome", "\(page)"])
            wait(1); shoot("welcome-\(page + 1)")
        }
    }

    // MARK: The seven designs of 2026-12-22

    /// The bigger board in each rival's film, held sideways.
    func test31Sideways() {
        for rival in ["apprentice", "cub", "hunter", "berserker", "lionheart", "masters"] {
            begin(game + sample + ["-showcaseRival", rival, "-showcaseClock", "5+0"])
            wait(2)
            XCUIDevice.shared.orientation = .landscapeLeft
            wait(6); shoot("side-\(rival)")
            XCUIDevice.shared.orientation = .portrait
            wait(1)
        }
    }

    func test32SidewaysFlat() {
        for rival in ["cub", "masters"] {
            begin(game + sample + ["-showcaseRival", rival, "-showcaseClock", "5+0", "-boardTilt", "flat"])
            wait(2)
            XCUIDevice.shared.orientation = .landscapeLeft
            wait(6); shoot("side-\(rival)-flat")
            XCUIDevice.shared.orientation = .portrait
            wait(1)
        }
    }

    /// Before the first game: the army's card in Rooms, and the Trophy Hall's empty frames.
    func test33EmptyCorners() {
        // Each opened by a launch word: the Home's 3D board keeps a slow Mac too busy to be asked for a button.
        begin(Self.free + ["-showcaseShortcuts", "YES"])
        wait(6); shoot("new-rooms")
        begin(Self.free + ["-tourRoom", "trophies"])
        wait(6); pages("new-trophies", 3)
    }

    /// The hall with its busts and best wins.
    func test38Rooms() {
        begin(sample + ["-tourRoom", "trophies"])
        wait(6); pages("trophies", 4)
        begin(sample + ["-tourRoom", "famous"])
        wait(6); shoot("famous-1")
        begin(sample + ["-showcaseShortcuts", "YES"])
        wait(6); shoot("rooms")
    }

    /// The nine doors, and a tap on today's.
    func test34DungeonDoors() {
        begin(sample + ["-tourRoom", "dungeon"])
        wait(6); pages("doors", 2)
        toTop()
        let doors = anythings("0 of 9 cells escaped").firstMatch
        guard doors.exists else { print("TAPNOTE TOUR no doors"); return }
        // Three to a row, so the third door is at the end of the first.
        for spot in 0..<9 {
            let x = (CGFloat(spot % 3) + 0.5) / 3, y = (CGFloat(spot / 3) + 0.5) / 3
            doors.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap()
            wait(2)
            if !doors.exists || !doors.isHittable { print("TAPNOTE TOUR door \(spot + 1) opened"); wait(2); shoot("doors-cell"); return }
        }
        print("TAPNOTE TOUR no door opened")
    }

    // MARK: Big letters, each screen opened by a launch word

    func test40BigHome() {
        begin(sample + Self.premium)
        wait(3); pages("home", 4)
        begin(sample + ["-tourRoom", "road"])
        wait(5); pages("road", 3)
        begin(sample + ["-showcaseShortcuts", "YES"])
        wait(5); shoot("rooms")
        begin(sample + ["-showcaseYou", "YES"])
        wait(5); shoot("you")
    }

    func test41BigRooms() {
        begin(sample + ["-tourRoom", "trophies"])
        wait(5); pages("trophies", 4)
        begin(sample + ["-tourRoom", "dungeon"])
        wait(5); pages("doors", 3)
        begin(sample + ["-tourRoom", "famous"])
        wait(5); shoot("famous")
        begin(sample + ["-showcaseOpen", "army"])
        wait(5); pages("army", 3)
    }

    func test42BigPages() {
        begin(sample + Self.free + ["-showcaseOpen", "newgame"])
        wait(4); pages("newgame", 4)
        begin(Self.free + ["-showcaseOpen", "premium"])
        wait(4); pages("premium", 3)
        begin(sample + ["-showcaseOpen", "games", "-tourRewind", "YES"])
        wait(4); shoot("games")
        if step(buttons(containing: "moments to rewrite"), patience: 20) { wait(5); pages("rewind", 3) }
        begin(sample + Self.premium + ["-showcaseOpen", "settings"])
        wait(4); pages("settings", 3)
    }

    func test43BigLearn() {
        begin(sample + ["-showcaseOpen", "learn"])
        wait(4); pages("learn", 4)
        begin(sample + ["-showcaseOpen", "dna"])
        wait(4); pages("dna", 4)
        begin(sample + ["-showcaseOpen", "puzzles"])
        wait(4); pages("puzzles", 3)
    }

    // MARK: Big letters, the pages the first walk did not open

    func test44BigDoors() {
        for door in ["lessons", "openings", "endgames", "calculation", "puzzledoor"] {
            begin(sample + Self.premium + ["-showcaseOpen", door])
            wait(4); pages("door-\(door)", 3)
        }
        begin(sample + ["-showcaseDaily", "YES"])
        wait(6); shoot("daily")
    }

    func test45BigGame() {
        let flat = ["-showcase", "game", "-showcaseClock", "5+0", "-showcase3D", "NO"]
        begin(flat + sample + ["-showcaseRival", "cub"])
        wait(5); shoot("game")
        begin(flat + sample + ["-showcaseRival", "cub", "-showcaseCoach", "open"])
        wait(6); shoot("game-coach"); slide(0.4); shoot("game-coach-2")
        begin(["-showcase", "game", "-showcase3D", "NO", "-showcaseRival", "cub", "-showcaseClock", "none",
               "-showcaseDNA", "YES", "-showcaseArmy", "fresh", "-showcaseMoves", "e2e4-e7e5-d1h5-b8c6-f1c4-g8f6"])
        for square in ["h5,", "f7,"] {
            let found = buttons(startingWith: square).firstMatch
            guard found.waitForExistence(timeout: 30) else { return }
            found.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        wait(12); shoot("won-1"); slide(0.35); shoot("won-2"); slide(0.35); shoot("won-3")
    }

    func test46BigPeople() {
        begin(sample + ["-tourRoom", "friend"])
        wait(6); pages("friend", 3)
        begin(sample + ["-tourRoom", "online"])
        wait(6); pages("online", 2)
        for page in 0..<4 {
            begin(["-showcaseWelcome", "\(page)"])
            wait(3); shoot("welcome-\(page + 1)")
        }
    }

    func test47BigMore() {
        begin(sample + Self.free + ["-showcaseOpen", "newgame"])
        wait(4)
        if step(buttons("rival-page-row"), scrolls: true, patience: 20) { wait(2); pages("rivalpage", 4) }
        begin(sample + ["-showcaseOpen", "analyze"])
        wait(4); pages("analyze", 2)
        if step(buttons(startingWith: "Set up position"), scrolls: true, patience: 10) { wait(2); shoot("analyze-editor") }
        begin(sample + Self.premium + ["-showcaseOpen", "learn"])
        wait(4)
        if step(vineCard, scrolls: true, patience: 10) { wait(2); pages("vine", 3) }
        begin(sample + Self.premium + ["-showcaseOpen", "learn"])
        wait(4)
        if step(app.buttons.matching(NSPredicate(format: "label == 'Start' OR label == 'Train more'")), scrolls: true, patience: 10) {
            wait(5); shoot("session-1")
            step(buttons("Skip the lesson"), patience: 6); step(buttons("Let's go"), patience: 6)
            wait(4); shoot("session-2")
        }
    }

    /// The places the last look at very big letters changed, part one.
    func test49LastPages() {
        begin(["-showcaseWelcome", "2"])
        wait(5); shoot("last-welcome"); slide(0.5); shoot("last-welcome-low")
        begin(sample + Self.premium + ["-showcaseOpen", "lessons"])
        wait(4); slide(); shoot("last-lessons")
        begin(sample + Self.premium + ["-showcaseOpen", "endgames"])
        wait(4); shoot("last-endgames")
        begin(sample + ["-showcaseDaily", "YES"])
        wait(8); shoot("last-daily")
        begin(["-showcase", "game", "-showcaseClock", "5+0", "-showcase3D", "NO", "-showcaseRival", "cub",
               "-showcaseCoach", "open"] + sample)
        wait(6); shoot("last-coach")
    }

    /// Part two.
    func test50LastPages() {
        begin(sample + ["-showcaseOpen", "analyze"])
        wait(4)
        if step(buttons(startingWith: "Set up position"), scrolls: true, patience: 10) { wait(6); shoot("last-editor") }
        begin(sample + Self.premium + ["-showcaseOpen", "learn"])
        wait(4)
        if step(vineCard, scrolls: true, patience: 10) { wait(4); shoot("last-vine") }
        begin(sample + Self.premium + ["-showcaseOpen", "learn"])
        wait(4)
        if step(app.buttons.matching(NSPredicate(format: "label == 'Start' OR label == 'Train more'")), scrolls: true, patience: 10) {
            wait(6); shoot("last-session")
        }
        begin(sample + ["-showcaseOpen", "dna"])
        wait(4); shoot("last-dna"); slide(0.35); shoot("last-dna-low")
    }

    /// The army under its bar and the boards in Settings, in any letters.
    func test51ArmyAndBoards() {
        begin(sample + ["-showcaseOpen", "army"])
        wait(5); shoot("last-army-1"); slide(0.12); shoot("last-army-2"); slide(0.3); shoot("last-army-3"); slide(); shoot("last-army-4")
        begin(sample + Self.premium + ["-showcaseOpen", "settings"])
        wait(4); pages("last-settings", 5)
    }

    func test35SettingsJumps() {
        begin(sample + Self.premium + ["-showcaseOpen", "settings"])
        wait(1); shoot("jump-look")
        for part in ["Coach", "Sound", "About"] {
            if step(buttons(part)) { wait(1); shoot("jump-\(part.lowercased())") }
        }
        if step(buttons(startingWith: "Write to us"), scrolls: true) { shoot("write-to-us") }
    }
}

final class TourDark: ScreenTour {}
final class TourMiddle: ScreenTour { override var tone: String { "middle" } }
final class TourLight: ScreenTour { override var tone: String { "light" } }
/// The same walk with the text size many people over 50 pick.
final class TourBigText: ScreenTour {
    override var tone: String { "middle" }
    override var suffix: String { "-big" }
    override var more: [String] { ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"] }
}
