import SwiftUI
import UIKit

/// Into a room of the castle (Alex picked Castle doors, 2026-12-14): two tall dark wooden doors
/// with gold trim swing shut over the screen, meet with a soft thud, and swing open again onto
/// the room, which is set up while they are closed. `onMidpoint` comes when they are shut,
/// `onComplete` once they are gone.
struct CastleDoorsOverlay: View {
    var onMidpoint: () -> Void
    var onComplete: () -> Void
    /// For pictures: hold the move at this point (0...1) instead of playing it.
    var stillAt: Double? = nil

    /// The whole move. Shut by 0.3, held to 0.44, open from 0.46.
    static let duration: TimeInterval = 1.1
    static let shutAt = 0.3
    static let midpoint = 0.38
    static let openFrom = 0.46

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("haptics") private var hapticsOn = true

    @State private var startedAt: Date?
    @State private var thudded = false
    @State private var swapped = false
    @State private var completed = false

    static let gold = Color(red: 0.788, green: 0.639, blue: 0.361) // #C9A35C
    private static let woodDark = Color(red: 0.133, green: 0.094, blue: 0.059) // #22180F
    private static let woodLight = Color(red: 0.227, green: 0.165, blue: 0.102) // #3A2A1A
    private static let light = Color(red: 1.0, green: 0.78, blue: 0.45)

    private var duration: TimeInterval { reduceMotion ? 0.3 : Self.duration }

    var body: some View {
        TimelineView(.animation(paused: completed)) { context in
            stage(progress: progress(at: context.date))
                .onChange(of: context.date) { _, now in
                    advance(progress: progress(at: now))
                }
        }
        .ignoresSafeArea()
        .allowsHitTesting(!completed)
        .accessibilityHidden(true)
        .onAppear { startedAt = .now }
    }

    private func progress(at date: Date) -> Double {
        if let stillAt { return stillAt }
        guard let startedAt else { return 0 }
        return min(max(date.timeIntervalSince(startedAt) / duration, 0), 1)
    }

    private func advance(progress p: Double) {
        guard stillAt == nil else { return }
        if !thudded, p >= (reduceMotion ? 0.4 : Self.shutAt) {
            thudded = true
            if hapticsOn, !reduceMotion {
                UIImpactFeedbackGenerator(style: .heavy).impactOccurred(intensity: 0.7)
            }
        }
        if !swapped, p >= (reduceMotion ? 0.5 : Self.midpoint) {
            swapped = true
            onMidpoint()
        }
        if !completed, p >= 1 {
            completed = true
            onComplete()
        }
    }

    /// How far the doors stand open, in degrees: 90 before they swing in, 0 shut, -95 swung
    /// out of the way.
    static func angle(at p: Double) -> Double {
        if p < shutAt { return 90 * (1 - easeOut(p / shutAt)) }
        if p < openFrom { return 0 }
        return -95 * easeInOut((p - openFrom) / (1 - openFrom))
    }

    @ViewBuilder
    private func stage(progress p: Double) -> some View {
        if reduceMotion {
            // A short plain fade through dark wood.
            Self.woodDark.opacity(p < 0.5 ? p / 0.5 : (1 - p) / 0.5)
        } else {
            let angle = Self.angle(at: p)
            let opening = p > Self.openFrom ? (p - Self.openFrom) / (1 - Self.openFrom) : 0
            GeometryReader { geo in
                let half = geo.size.width / 2
                ZStack {
                    // Warm light spills through the gap as the doors part.
                    Self.light
                        .opacity(0.35 * sin(min(opening * 2.2, 1) * .pi))
                        .blendMode(.plusLighter)
                    HStack(spacing: 0) {
                        door(left: true, width: half, height: geo.size.height)
                            .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), anchor: .leading,
                                              perspective: 0.55)
                        door(left: false, width: half, height: geo.size.height)
                            .rotation3DEffect(.degrees(-angle), axis: (x: 0, y: 1, z: 0), anchor: .trailing,
                                              perspective: 0.55)
                    }
                    // They fade out at the very end so no edge lingers at the sides.
                    .opacity(1 - Self.smooth((p - 0.9) / 0.1))
                }
            }
        }
    }

    private func door(left: Bool, width: CGFloat, height: CGFloat) -> some View {
        let inset: CGFloat = 18
        return ZStack {
            LinearGradient(colors: left ? [Self.woodDark, Self.woodLight, Color(red: 0.165, green: 0.122, blue: 0.078)]
                                        : [Color(red: 0.165, green: 0.122, blue: 0.078), Self.woodLight, Self.woodDark],
                           startPoint: .leading, endPoint: .trailing)
            // Planks.
            HStack(spacing: 0) {
                ForEach(0..<4, id: \.self) { _ in
                    Rectangle().fill(.clear)
                        .overlay(alignment: .trailing) { Rectangle().fill(.black.opacity(0.18)).frame(width: 1) }
                }
            }
            // The gold arch inlaid in each leaf.
            UnevenRoundedRectangle(topLeadingRadius: width * 0.42, bottomLeadingRadius: 6,
                                   bottomTrailingRadius: 6, topTrailingRadius: width * 0.42, style: .continuous)
                .strokeBorder(Self.gold.opacity(0.85), lineWidth: 2)
                .padding(inset)
                .padding(.top, 30)
                .padding(.bottom, 24)
            // The iron ring by the seam.
            Circle()
                .strokeBorder(Self.gold, lineWidth: 3)
                .frame(width: 20, height: 20)
                .frame(maxWidth: .infinity, alignment: left ? .trailing : .leading)
                .padding(.horizontal, 14)
        }
        .frame(width: width, height: height)
        // The seam where the two leaves meet.
        .overlay(alignment: left ? .trailing : .leading) {
            Rectangle().fill(Self.gold.opacity(0.9)).frame(width: 1.5)
        }
    }

    static func smooth(_ x: Double) -> Double {
        let t = min(max(x, 0), 1)
        return t * t * (3 - 2 * t)
    }

    static func easeOut(_ x: Double) -> Double {
        let t = min(max(x, 0), 1)
        return 1 - pow(1 - t, 3)
    }

    static func easeInOut(_ x: Double) -> Double {
        let t = min(max(x, 0), 1)
        return t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
    }
}
