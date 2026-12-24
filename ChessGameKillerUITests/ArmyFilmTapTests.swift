import XCTest

/// The army's film, from Home's "Meet your army" card: Skip brings the player to the army page,
/// where the film points ("Every piece remembers."), not back to Home (Alex, 2026-12-14).
final class ArmyFilmTapTests: TapTestCase {
    func testSkipOnTheArmyFilmOpensTheArmyPage() {
        launch(["-armyExplainerSeen", "NO"])
        let skip: (Look) -> Thing? = { $0.last("Skip the film") }
        // The card lies low on Home, half under the fixed bar, so the page goes up first.
        press("Meet your army on Home", { $0.last(identifier: "home.meetArmy") }, scrolls: true,
              until: { skip($0) != nil }, else: "Meet your army on Home did not play the film")
        press("Skip on the army film", skip, until: { $0.last("Every piece remembers.") != nil },
              else: "Skip on the army film did not open the army page")

        // The launch argument holds "seen" at NO for the whole run, so the army page's own
        // first-open film plays once more here (a player's seen mark sticks). Skip it again.
        for _ in 0..<3 {
            guard let film = glimpse(for: 4, skip) else { break }
            touch(film, "Skip on the army page's film")
        }

        // The army's Noir board: a tapped piece's name shows on the gold plate, and the plate
        // opens its story (Alex, 2026-12-14).
        press("The queen on the army's board", { $0.last(identifier: "armySquare-queen") }, scrolls: true,
              until: { $0.last(identifier: "armyNameplate")?.label.contains("Queen") == true },
              else: "Tapping the queen did not put her on the plate")
        press("The army's name plate", { $0.last(identifier: "armyNameplate") }, scrolls: true,
              until: { $0.last("Recruit · Queen") != nil }, else: "The name plate did not open the queen's story")
    }

    /// TEMPORARY: which kind of touch opens the queen's story.
    func testPlateProbe() {
        launch(["-armyExplainerSeen", "NO"])
        let skip: (Look) -> Thing? = { $0.last("Skip the film") }
        press("Meet your army on Home", { $0.last(identifier: "home.meetArmy") }, scrolls: true,
              until: { skip($0) != nil }, else: "Meet your army on Home did not play the film")
        press("Skip on the army film", skip, until: { $0.last("Every piece remembers.") != nil },
              else: "Skip on the army film did not open the army page")
        for _ in 0..<3 {
            guard let film = glimpse(for: 4, skip) else { break }
            touch(film, "Skip on the army page's film")
            Thread.sleep(forTimeInterval: 1.5)
            shoot(stamped("second skip"))
        }
        press("The queen on the army's board", { $0.last(identifier: "armySquare-queen") }, scrolls: true,
              until: { $0.last(identifier: "armyNameplate")?.label.contains("Queen") == true },
              else: "Tapping the queen did not put her on the plate")
        func plates(_ title: String) {
            let all = look()?.things.filter { $0.identifier == "armyNameplate" || $0.label.contains("Recruit · Queen") } ?? []
            print("TAPNOTE PLATE \(title): " + all.map { "\($0.kind.rawValue) '\($0.label)' #\($0.identifier) \($0.frame)" }.joined(separator: " ; "))
        }
        func opened() -> Bool { glimpse(for: 6) { $0.last("Recruit · Queen") } != nil }
        plates("before")
        guard let plate = glimpse({ $0.last(identifier: "armyNameplate") }) else { return fail("no plate") }
        for (title, dx, dy) in [("middle", 0.5, 0.5), ("name", 0.3, 0.3), ("chevron", 0.95, 0.5)] {
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: plate.frame.minX + plate.frame.width * dx, dy: plate.frame.minY + plate.frame.height * dy)).tap()
            let open = opened()
            print("TAPNOTE PLATE a touch on the \(title) of the screen: opened \(open)")
            shoot(stamped("plate " + title))
            plates("after " + title)
            if open { return }
        }
        app.buttons["armyNameplate"].tap()
        print("TAPNOTE PLATE a touch on the button itself: opened \(opened())")
        shoot(stamped("plate button"))
        plates("after button")
    }

    // TEMPORARY: the quest's button, with the board's stone as it was and as it is now.
    private func questProbe(_ how: String, _ arguments: [String]) {
        launch(["-showcaseOpen", "army", "-showcaseArmy", "seasoned"] + arguments)
        guard let quest = glimpse({ page in
            page.last(startingWith: "TODAY'S QUEST") == nil ? nil : page.things.last { $0.kind == .button && $0.label.hasPrefix("Play the ") }
        }) else { return fail("no quest") }
        Thread.sleep(forTimeInterval: 2)
        shoot(stamped("quest " + how))
        guard let page = look() else { return fail("no look") }
        let board = page.things.filter { $0.identifier.hasPrefix("armySquare-") }.map(\.frame)
        print("TAPNOTE QUEST \(how): button \(quest.label) \(quest.frame), board from \(board.map(\.minY).min() ?? -1) to \(board.map(\.maxY).max() ?? -1), square \(board.first?.width ?? -1)")
        var left = false
        for (place, x) in [("middle", quest.frame.midX), ("edge", quest.frame.minX + 6)] where !left {
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: quest.frame.midY)).tap()
            left = glimpse(for: 10) { $0.last("Every piece remembers.") == nil ? true : nil } ?? false
            print("TAPNOTE QUEST \(how): a touch on its \(place) left the page: \(left)")
        }
        shoot(stamped("after quest " + how))
    }

    func testQuestProbeWithTheOldBoard() { questProbe("old", ["-noirBlocks", "YES"]) }
    func testQuestProbeWithTheNewBoard() { questProbe("new", ["-noirBlocks", "NO"]) }
}
