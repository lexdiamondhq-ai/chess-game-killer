import SwiftUI

/// Layout flag and shared types kept for settings compatibility, tests, and `homeRise`.
enum HomeLayout {
    static let key = "homeBoardSheet"
    static let defaultOn = true

    static func usesSheet(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: key) as? Bool ?? defaultOn
    }
}

/// Where the legacy sheet rested (kept for `HomeView` / snapshot test compatibility).
enum HomeSheetDetent: Int, CaseIterable {
    case board
    case half
    case full
}

/// The sheet's tabs (kept for `HomeView` / `ContentView` / snapshot test compatibility).
enum HomeSheetTab: Int, CaseIterable, Identifiable {
    case today, learn, you

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .today: return "Today"
        case .learn: return "Learn"
        case .you: return "You"
        }
    }

    var glyph: String {
        switch self {
        case .today: return Glyphs.today
        case .learn: return Glyphs.train
        case .you: return Glyphs.king
        }
    }
}

/// The sheet's measures on a screen this tall, all from the screen's foot.
struct HomeSheetMetrics {
    let total: CGFloat
    let safeTop: CGFloat
    let safeBottom: CGFloat

    static let stripHeight: CGFloat = 96
    static let peek: CGFloat = 120

    func height(of detent: HomeSheetDetent) -> CGFloat {
        switch detent {
        case .board:
            return Self.stripHeight + safeBottom
        case .half:
            let half: CGFloat = total * 0.56
            return max(half, 380)
        case .full:
            return total - safeTop - Self.peek
        }
    }

    var lowest: CGFloat { height(of: .board) }
    var highest: CGFloat { height(of: .full) }

    func height(_ detent: HomeSheetDetent, drag: CGFloat) -> CGFloat {
        let raw: CGFloat = height(of: detent) - drag
        if raw > highest {
            let over: CGFloat = raw - highest
            return highest + Self.band(over)
        }
        if raw < lowest {
            let under: CGFloat = lowest - raw
            return lowest - Self.band(under)
        }
        return raw
    }

    func progress(_ height: CGFloat) -> CGFloat {
        let span: CGFloat = max(highest - lowest, 1)
        let value: CGFloat = (height - lowest) / span
        return min(max(value, 0), 1)
    }

    func nearest(to height: CGFloat) -> HomeSheetDetent {
        var best: HomeSheetDetent = .half
        var distance: CGFloat = .greatestFiniteMagnitude
        for detent in HomeSheetDetent.allCases {
            let gap: CGFloat = abs(self.height(of: detent) - height)
            if gap < distance {
                distance = gap
                best = detent
            }
        }
        return best
    }

    static func band(_ distance: CGFloat) -> CGFloat {
        let limit: CGFloat = 70
        return limit * (1 - 1 / (distance / limit + 1))
    }
}

// MARK: - Motion

/// Each block of a tab rises into place a beat after the one above it, out of a soft blur.
private struct HomeRise: ViewModifier {
    let index: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        let up: Bool = shown || reduceMotion
        content
            .opacity(up ? 1 : 0)
            .offset(y: up ? 0 : 18)
            .blur(radius: up ? 0 : 6)
            .scaleEffect(up ? 1 : 0.98, anchor: .top)
            .onAppear {
                // Shown already, so turning Reduce Motion off later can't hide it.
                guard !reduceMotion else {
                    shown = true
                    return
                }
                let delay: Double = 0.06 + Double(index) * 0.06
                withAnimation(.spring(response: 0.55, dampingFraction: 0.82).delay(delay)) { shown = true }
            }
    }
}

extension View {
    /// Rises into place in turn: `index` 0 first.
    func homeRise(_ index: Int) -> some View {
        modifier(HomeRise(index: index))
    }
}
