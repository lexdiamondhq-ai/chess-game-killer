import XCTest
@testable import ChessGameKiller

/// How Home feels under the finger: the bottom bar's return, the turning board's pause, the
/// fade behind the bar and the dashes under the rival cards.
final class HomeFeelTests: XCTestCase {

    // MARK: The bottom bar

    func testScrollingDownSlidesTheBarAwayOverEightyPoints() {
        var scroll = HomeBarScroll()
        XCTAssertEqual(scroll.step(from: 300, to: 320, tuckStart: 200), .hide(0.25))
        XCTAssertEqual(scroll.step(from: 320, to: 400, tuckStart: 200), .hide(1))
    }

    func testASlowScrollUpBringsTheBarBack() {
        var scroll = HomeBarScroll()
        _ = scroll.step(from: 300, to: 400, tuckStart: 200)
        // A third of a point at a time: no single step is big, the travel adds up.
        var page: CGFloat = 400
        var steps: [HomeBarScroll.Step] = []
        for _ in 0..<12 {
            steps.append(scroll.step(from: page, to: page - 1.0 / 3, tuckStart: 200))
            page -= 1.0 / 3
        }
        XCTAssertEqual(steps.first, .stay, "One hair's breadth is not yet a scroll up")
        XCTAssertEqual(steps.last, .show, "Four points of slow travel up bring the bar back")
        XCTAssertTrue(steps.contains(.show))
    }

    func testAHardScrollUpStillBringsTheBarBackAtOnce() {
        var scroll = HomeBarScroll()
        _ = scroll.step(from: 300, to: 400, tuckStart: 200)
        XCTAssertEqual(scroll.step(from: 400, to: 390, tuckStart: 200), .show)
    }

    func testATrembleDoesNotBringTheBarBack() {
        var scroll = HomeBarScroll()
        _ = scroll.step(from: 300, to: 400, tuckStart: 200)
        XCTAssertEqual(scroll.step(from: 400, to: 399.5, tuckStart: 200), .stay)
        XCTAssertEqual(scroll.step(from: 399.5, to: 400, tuckStart: 200), .hide(0.5 / 80))
        XCTAssertEqual(scroll.rise, 0, "Going down again starts the count afresh")
        XCTAssertEqual(scroll.step(from: 400, to: 399.5, tuckStart: 200), .stay)
    }

    func testTheBarAlwaysShowsAboveWhereTheHeaderTucks() {
        var scroll = HomeBarScroll()
        XCTAssertEqual(scroll.step(from: 100, to: 150, tuckStart: 200), .show, "Scrolling down near the top")
        XCTAssertEqual(scroll.step(from: 150, to: 150, tuckStart: 200), .show)
        XCTAssertEqual(scroll.step(from: 400, to: 400, tuckStart: 200), .stay, "No travel, nothing to do")
    }

    // MARK: The turning board

    func testTheBoardHoldsItsAngleWhileCoveredAndGoesOnFromThere() {
        var clock = HomeOrbitClock(startsStill: false)
        XCTAssertEqual(clock.time(at: 1000), 1000)
        clock.stop(at: 1010)
        XCTAssertTrue(clock.isStopped)
        XCTAssertEqual(clock.time(at: 1010), 1010)
        XCTAssertEqual(clock.time(at: 1500), 1010, "Under Settings the board stays where it was")
        clock.go(at: 1500)
        XCTAssertFalse(clock.isStopped)
        XCTAssertEqual(clock.time(at: 1500), 1010, "It goes on from there, with no jump")
        XCTAssertEqual(clock.time(at: 1502), 1012)
    }

    func testStoppingTwiceKeepsTheFirstStop() {
        var clock = HomeOrbitClock(startsStill: false)
        clock.stop(at: 50)
        clock.stop(at: 80)
        clock.go(at: 100)
        clock.go(at: 140)
        XCTAssertEqual(clock.time(at: 140), 90)
        clock.stop(at: 150)
        clock.go(at: 170)
        XCTAssertEqual(clock.time(at: 170), 100, "A second pause is taken off as well")
    }

    func testABoardThatStartsStillRestsAtItsStartingAngle() {
        var clock = HomeOrbitClock(startsStill: true)
        XCTAssertEqual(clock.time(at: 5000), 0, "Reduce Motion: the board as it has always stood")
        clock.go(at: 5000)
        XCTAssertEqual(clock.time(at: 5000), 0)
        XCTAssertEqual(clock.time(at: 5003), 3)
    }

    // MARK: The fade behind the bar

    func testTheFadeRunsSolidFromTheBarsEdgeToTheBottomOfTheScreen() {
        let stops = HomeBottomFade.stops(below: 34)
        XCTAssertEqual(stops.count, 4)
        XCTAssertEqual(stops[0].strength, 0)
        XCTAssertEqual(stops[0].location, 0)
        // Nearly solid at the top of the bar, 72 points above the safe edge: 12 points down a
        // 118 point fade (84 above the safe edge, 34 below it).
        XCTAssertEqual(stops[1].strength, 0.94)
        XCTAssertEqual(stops[1].location, 12.0 / 118, accuracy: 0.0001)
        // Solid at the safe edge, and on through the home-indicator strip.
        XCTAssertEqual(stops[2].strength, 1)
        XCTAssertEqual(stops[2].location, 84.0 / 118, accuracy: 0.0001)
        XCTAssertEqual(stops[3].strength, 1)
        XCTAssertEqual(stops[3].location, 1)
        for (earlier, later) in zip(stops, stops.dropFirst()) {
            XCTAssertLessThanOrEqual(earlier.location, later.location)
        }
    }

    func testAPhoneWithNoStripBelowKeepsTheSameShape() {
        let stops = HomeBottomFade.stops(below: 0)
        XCTAssertEqual(stops[1].location, 12.0 / 84, accuracy: 0.0001)
        XCTAssertEqual(stops[2].location, 1)
    }

    func testTheLastCardRestsJustAboveTheBar() {
        // Alex, 2026-12-19: a small even gap between the last card and the bar, not 120 points.
        XCTAssertEqual(HomeBottomFade.pageEnd, 86)
        XCTAssertEqual(HomeBottomFade.pageEnd - HomeBottomFade.barReach, 14)
        // The fade begins in that gap, so it never hazes the black Chess DNA card's gold edge.
        XCTAssertLessThan(HomeBottomFade.height, HomeBottomFade.pageEnd)
        XCTAssertGreaterThan(HomeBottomFade.height, HomeBottomFade.barReach)
    }

    func testTheBoardKeepsItsHeightWhenResumeIsAlreadyClear() {
        // A 759 point screen, the card ending 300 points down the page: room to spare.
        XCTAssertEqual(HomeBottomFade.boardHeight(usual: 258, screen: 759, cardBottom: 300, gap: 18), 258)
        XCTAssertEqual(HomeBottomFade.boardHeight(usual: 258, screen: 759, cardBottom: 0, gap: 18), 258,
                       "Not measured yet")
    }

    func testTheBoardGivesWayJustEnoughForResumeToClearTheFade() {
        // The games shelf pushes the card's end to 400 points down the page.
        let board = HomeBottomFade.boardHeight(usual: 258, screen: 759, cardBottom: 400, gap: 18)
        XCTAssertEqual(board, 215)
        // The card then ends no deeper than the allowed dip into the fade's top.
        let cardEnd: CGFloat = board + 18 + 400
        XCTAssertEqual(cardEnd, 759 - HomeBottomFade.boardRoom + HomeBottomFade.dip)
    }

    func testTheBoardNeverGetsTiny() {
        XCTAssertEqual(HomeBottomFade.boardHeight(usual: 258, screen: 759, cardBottom: 700, gap: 18),
                       HomeBottomFade.smallestBoard)
        XCTAssertEqual(HomeBottomFade.boardHeight(usual: 180, screen: 500, cardBottom: 700, gap: 18), 180,
                       "And never bigger than usual")
    }

    // MARK: The dashes under the rival cards

    func testTheCardInFrontIsReadFromTheScroll() {
        // Six cards 361 points wide, 16 apart.
        let width: CGFloat = 6 * 361 + 5 * 16
        func front(_ offset: CGFloat) -> Int? {
            HomeRivalPager.front(offset: offset, contentWidth: width, count: 6, spacing: 16)
        }
        XCTAssertEqual(front(0), 0)
        XCTAssertEqual(front(377 * 2), 2, "Put on the third rival, the third dash is lit")
        XCTAssertEqual(front(377 * 2 - 100), 2)
        XCTAssertEqual(front(377 * 1.4), 1)
        XCTAssertEqual(front(377 * 1.6), 2)
        XCTAssertEqual(front(377 * 5), 5)
    }

    func testThePagerPulledPastItsEndsStaysOnTheEndCards() {
        let width: CGFloat = 6 * 361 + 5 * 16
        XCTAssertEqual(HomeRivalPager.front(offset: -80, contentWidth: width, count: 6, spacing: 16), 0)
        XCTAssertEqual(HomeRivalPager.front(offset: 9000, contentWidth: width, count: 6, spacing: 16), 5)
    }

    func testAPagerNotYetLaidOutHasNoFrontCard() {
        XCTAssertNil(HomeRivalPager.front(offset: 0, contentWidth: 0, count: 6, spacing: 16))
        XCTAssertNil(HomeRivalPager.front(offset: 0, contentWidth: 400, count: 0, spacing: 16))
    }
}
