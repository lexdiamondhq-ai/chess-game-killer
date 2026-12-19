import SwiftUI

// The small rules behind how Home feels under the finger, kept apart from the views so each
// can be checked on its own.

/// When the bottom bar leaves and comes back as the page scrolls. Scrolling down past where the
/// header tucks away slides it off; any scroll up brings it back, however slow: a slow drag
/// moves the page a fraction of a point at a time, so the upward travel is added up instead of
/// asking for one big step.
struct HomeBarScroll: Equatable {
    enum Step: Equatable {
        /// Bring the bar all the way back.
        case show
        /// Slide the bar this much farther away (a share of the whole way, 0 to 1).
        case hide(CGFloat)
        case stay
    }

    /// How far the page has gone back up since it last went down, in points.
    private(set) var rise: CGFloat = 0

    /// The upward travel that brings the bar back: enough that a resting finger's tremble
    /// doesn't, little enough that the slowest drag does within a moment.
    static let comeBack: CGFloat = 3
    /// The downward travel over which the bar slides all the way off.
    static let slide: CGFloat = 80

    init() {}

    /// One step of the page, from `old` to `new` points scrolled. At or above `tuckStart` the
    /// bar always shows.
    mutating func step(from old: CGFloat, to new: CGFloat, tuckStart: CGFloat) -> Step {
        let delta: CGFloat = new - old
        if new <= tuckStart {
            rise = 0
            return .show
        }
        if delta < 0 {
            rise -= delta
            return rise >= Self.comeBack ? .show : .stay
        }
        if delta > 0 {
            rise = max(0, rise - delta)
            return .hide(delta / Self.slide)
        }
        return .stay
    }
}

/// The time the turning board on Home turns by. It stops while Home is covered (Settings,
/// Analyze, New game) or the app is away, and goes on from where it stopped: the board no
/// longer snaps back to its start.
struct HomeOrbitClock: Equatable {
    /// The seconds spent stopped so far, taken off the real time.
    private var away: Double = 0
    /// The real time it stopped at; nil while it runs.
    private var stoppedAt: Double?

    /// A board that starts out still (Reduce Motion, or Home opening under another screen)
    /// rests at its starting angle, as it always has, and turns on from there if it is let go.
    init(startsStill: Bool) {
        stoppedAt = startsStill ? 0 : nil
    }

    var isStopped: Bool { stoppedAt != nil }

    /// The board's time at the real time `now`.
    func time(at now: Double) -> Double {
        (stoppedAt ?? now) - away
    }

    mutating func stop(at now: Double) {
        guard stoppedAt == nil else { return }
        stoppedAt = now
    }

    mutating func go(at now: Double) {
        guard let stopped = stoppedAt else { return }
        away += now - stopped
        stoppedAt = nil
    }
}

/// The dark fade the page sinks into behind the bottom bar. It begins above the bar and runs
/// on to the very bottom of the screen, so nothing shows sharp in the strip under the bar.
enum HomeBottomFade {
    /// How far above the bottom safe edge the fade begins.
    static let height: CGFloat = 150
    /// The share of `height` over which it comes up to nearly solid, just above the bar.
    static let nearlySolidAt: CGFloat = 0.45
    static let nearlySolid: Double = 0.94
    /// How far the Next game card's lower edge may dip into the top of the fade: its padding
    /// and a faint first touch, with the Resume pill still plain to see.
    static let dip: CGFloat = 24
    /// The turning board never gets smaller than this to make room.
    static let smallestBoard: CGFloat = 190

    /// The fade's strengths, top to bottom, for a fade that runs `below` points under the safe
    /// edge (the home-indicator strip): solid from the safe edge down.
    static func stops(below: CGFloat) -> [(strength: Double, location: CGFloat)] {
        let total: CGFloat = height + max(below, 0)
        return [(0, 0),
                (nearlySolid, height * nearlySolidAt / total),
                (1, height / total),
                (1, 1)]
    }

    /// The board's height with a game under way: the usual one, or as much smaller as it takes
    /// for the Next game card (its lower edge `cardBottom` points down the page) to stand clear
    /// of the fade, so Resume is seen without scrolling. `screen` is Home's height inside the
    /// safe area, `gap` the space between the board and the page's top edge.
    static func boardHeight(usual: CGFloat, screen: CGFloat, cardBottom: CGFloat, gap: CGFloat) -> CGFloat {
        guard cardBottom > 0 else { return usual }
        let room: CGFloat = screen - height + dip - gap - cardBottom
        return min(usual, max(smallestBoard, room))
    }
}

/// The rival cards on Home, swiped sideways: which card is really in front, read from where the
/// row has been scrolled to, so the gold dashes under it can never point at another.
enum HomeRivalPager {
    /// The card in front, 0 for the first. `offset` is how far the row has been scrolled,
    /// `contentWidth` the whole row's width: `count` cards of one width, `spacing` apart.
    static func front(offset: CGFloat, contentWidth: CGFloat, count: Int, spacing: CGFloat) -> Int? {
        guard count > 0 else { return nil }
        let page: CGFloat = (contentWidth - spacing * CGFloat(count - 1)) / CGFloat(count)
        guard page > 0 else { return nil }
        let index = Int((offset / (page + spacing)).rounded())
        return min(max(index, 0), count - 1)
    }
}
