import XCTest
@testable import ChessGameKiller

@MainActor
final class AppRouterTests: XCTestCase {
    func testDirectCoverPresentationAndDismissal() {
        let router = AppRouter()
        XCTAssertFalse(router.isPresenting)

        router.present(.puzzles)
        XCTAssertTrue(router.isPresenting)
        XCTAssertEqual(router.cover?.id, "puzzles")
        XCTAssertNil(router.sheet)

        router.dismissAll()
        XCTAssertNil(router.cover)
        XCTAssertFalse(router.isPresenting)
    }

    func testPresentingCoverOverActiveCoverQueuesUntilDismissed() {
        let router = AppRouter()
        router.present(.daily)
        XCTAssertEqual(router.cover?.id, "daily")

        router.present(.puzzles)
        // Dismisses the active cover first and queues the next.
        XCTAssertNil(router.cover)
        XCTAssertNil(router.sheet)

        router.coverDidDismiss()
        XCTAssertEqual(router.cover?.id, "puzzles")
    }

    func testPresentingSheetOverActiveCoverQueuesUntilCoverDismisses() {
        let router = AppRouter()
        router.present(.army)
        XCTAssertEqual(router.cover?.id, "army")

        router.present(.settings)
        XCTAssertNil(router.cover)
        XCTAssertNil(router.sheet)

        router.coverDidDismiss()
        XCTAssertEqual(router.sheet, .settings)
    }

    func testPresentingCoverOverActiveSheetQueuesUntilSheetDismisses() {
        let router = AppRouter()
        router.present(.newGame)
        XCTAssertEqual(router.sheet, .newGame)

        router.present(.daily)
        XCTAssertNil(router.sheet)
        XCTAssertNil(router.cover)

        router.sheetDidDismiss()
        XCTAssertEqual(router.cover?.id, "daily")
    }

    func testDismissAllRunsCompletionImmediatelyWhenIdleAndAfterDismissWhenPresenting() {
        let router = AppRouter()
        var ran = 0
        router.dismissAll { ran += 1 }
        XCTAssertEqual(ran, 1)

        router.present(.puzzles)
        router.dismissAll { ran += 1 }
        XCTAssertEqual(ran, 1)
        XCTAssertNil(router.cover)

        router.coverDidDismiss()
        XCTAssertEqual(ran, 2)
    }

    func testDismissAllClearsPreviouslyQueuedTransition() {
        let router = AppRouter()
        router.present(.daily)
        router.present(.puzzles)
        var finished = false
        router.dismissAll { finished = true }

        router.coverDidDismiss()
        XCTAssertTrue(finished)
        XCTAssertNil(router.cover)
        XCTAssertNil(router.sheet)
    }

    func testExternalLinksBlockedDuringLaunchOnboardingAndWelcomeFilm() {
        let router = AppRouter()
        XCTAssertFalse(router.isBlockingExternalLinks)

        router.launchFilmActive = true
        XCTAssertTrue(router.isBlockingExternalLinks)
        router.launchFilmActive = false
        XCTAssertFalse(router.isBlockingExternalLinks)

        router.onboardingActive = true
        XCTAssertTrue(router.isBlockingExternalLinks)
        router.onboardingActive = false
        XCTAssertFalse(router.isBlockingExternalLinks)

        router.present(.welcomeFilm(choice: WelcomeChoice()))
        XCTAssertTrue(router.isBlockingExternalLinks)
        router.dismissAll()
        router.coverDidDismiss()
        XCTAssertFalse(router.isBlockingExternalLinks)
    }
}
