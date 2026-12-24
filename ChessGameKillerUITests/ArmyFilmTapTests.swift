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
}
