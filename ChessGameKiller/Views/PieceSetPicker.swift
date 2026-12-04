import SwiftUI

/// Settings > Pieces: one small tile, the size of the App icon ones, showing one knight of the set
/// the board wears, slowly turning. The other sets fan out behind it like a hand of cards; swipe
/// the tile left or right and the hand turns to the next one, which the board then wears
/// (Alex, 2026-11-30: "only one icon ... you can see the additional icons by swiping left or
/// right, there's like a fan motion"). It took over from one big card with all twelve pieces.
struct PieceSetPicker: View {
    @Binding var selection: PieceSet
    /// The board the sets are shown on: the one picked under Board.
    let board: SculptedLook
    let accent: Color
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale

    private struct DragSlice: Equatable {
        var offset: CGFloat = 0
        var sideways: Bool?
    }

    /// Live drag state; resets automatically if ScrollView or a system alert cancels the gesture.
    @GestureState private var gesture = DragSlice()
    /// Transient settle offset animated back to 0 right after a completed swipe.
    @State private var settle: CGFloat = 0
    /// Off-screen stills rendered in `.task`, avoiding synchronous Metal snapshots inside `View.body`.
    @State private var stills: [String: UIImage] = [:]

    private var drag: CGFloat { gesture.offset + settle }

    /// The front tile's side: a little larger than an App icon tile (66), as the one thing shown.
    private static let side: CGFloat = 76
    /// How far apart two neighbors stand: the cards lie flat in one straight row, side to side,
    /// each tucked a little under the one nearer the front (Alex: left to right, not curved).
    private static let gap: CGFloat = 50
    /// How far a finger travels to move the row by one tile: the same as the gap, so the cards
    /// stay under the finger.
    private static let travel: CGFloat = gap

    private var sets: [PieceSet] { PieceSet.allCases }
    private var index: Int { sets.firstIndex(of: selection) ?? 0 }
    /// Where the hand stands now, in tiles: the selection, less the drag.
    private var position: CGFloat { CGFloat(index) - drag }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                ForEach(sets) { set in
                    let offset = CGFloat(sets.firstIndex(of: set) ?? 0) - position
                    if abs(offset) < 2.6 {
                        tile(set, offset: offset)
                    }
                }
            }
            .frame(height: Self.side + 30)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .simultaneousGesture(swipe)

            VStack(spacing: 3) {
                Text(selection.title)
                    .font(.display(.title3, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(selection.blurb)
                    .font(.app(.footnote))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .contentTransition(.opacity)
            .animation(.easeOut(duration: 0.2), value: selection)
            .accessibilityHidden(true)
        }
        .padding(.vertical, 14)
        .task(id: "\(board.name)-\(Int(displayScale))") {
            guard SculptedAssets.shared.isLoaded else { return }
            for set in sets {
                guard !Task.isCancelled else { return }
                let look = set.dress(board)
                let key = look.name
                if stills[key] != nil { continue }
                if let cached = PieceSetShowcaseScene.cachedStill(of: look, side: Self.side, scale: displayScale) {
                    stills[key] = cached
                } else {
                    await Task.yield()
                    guard !Task.isCancelled else { return }
                    if let rendered = PieceSetShowcaseScene.still(of: look, side: Self.side, scale: displayScale) {
                        stills[key] = rendered
                    }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pieces")
        .accessibilityValue("\(selection.title). \(selection.blurb)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment where index + 1 < sets.count: selection = sets[index + 1]
            case .decrement where index > 0: selection = sets[index - 1]
            default: break
            }
        }
    }

    /// Drag the hand: it follows the finger, then settles on the nearest tile (a quick flick goes
    /// one further), and that set is picked.
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 6)
            .updating($gesture) { value, state, _ in
                // The page scrolls under a finger going up or down; only a sideways one turns the hand.
                if state.sideways == nil {
                    state.sideways = abs(value.translation.width) > abs(value.translation.height)
                }
                guard state.sideways == true else { return }
                state.offset = clampedOffset(for: value.translation.width)
            }
            .onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                let currentDrag = clampedOffset(for: value.translation.width)
                let flung = value.predictedEndTranslation.width / Self.travel
                let target = Int((CGFloat(index) - flung).rounded())
                let landing = min(max(target, 0), sets.count - 1)
                // The hand turns from where the finger left it to the new tile in one movement.
                let from = CGFloat(index) - currentDrag
                var quiet = Transaction()
                quiet.disablesAnimations = true
                withTransaction(quiet) {
                    selection = sets[landing]
                    settle = CGFloat(landing) - from
                }
                withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) { settle = 0 }
            }
    }

    private func clampedOffset(for width: CGFloat) -> CGFloat {
        var moved = width / Self.travel
        // Past either end it gives a little and no more.
        let low = CGFloat(index) - CGFloat(sets.count - 1)
        let high = CGFloat(index)
        if moved > high { moved = high + (moved - high) * 0.25 }
        if moved < low { moved = low + (moved - low) * 0.25 }
        return moved
    }

    /// One card of the row: in front it is the set's knight, turning; to each side, a still of it,
    /// smaller and dimmer the further out it sits.
    private func tile(_ set: PieceSet, offset: CGFloat) -> some View {
        let isFront = set == selection
        let distance = min(abs(offset), 2)
        let shape = RoundedRectangle(cornerRadius: 17, style: .continuous)
        return ZStack {
            LinearGradient(colors: [Color(white: 0.05), Color(red: 0.17, green: 0.13, blue: 0.1)],
                           startPoint: .top, endPoint: .bottom)
            face(set, isFront: isFront)
        }
        .frame(width: Self.side, height: Self.side)
        .clipShape(shape)
        .overlay { shape.strokeBorder(.white.opacity(0.1), lineWidth: 0.5) }
        .padding(3)
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .inset(by: scheme == .dark ? 0 : 1)
                .strokeBorder(accent, lineWidth: 2)
                .opacity(isFront && drag == 0 ? 1 : 0)
        }
        .shadow(color: Polish.cast(dark: scheme == .dark, strength: 1.75), radius: 6, y: 3)
        .scaleEffect(1 - 0.09 * distance)
        .brightness(-0.12 * distance)
        .opacity(abs(offset) > 2 ? Double(max(0, 2.6 - abs(offset)) / 0.6) : 1)
        .offset(x: Self.gap * offset)
        .zIndex(10 - Double(abs(offset)))
        .onTapGesture {
            guard !isFront else { return }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) { selection = set }
        }
    }

    @ViewBuilder
    private func face(_ set: PieceSet, isFront: Bool) -> some View {
        let look = set.dress(board)
        if isFront, PieceSetShowcaseScene.mayTurn, SculptedAssets.shared.isLoaded {
            PieceSetShowcaseView(look: look, turning: drag == 0)
        } else if let still = stills[look.name] ?? PieceSetShowcaseScene.cachedStill(of: look, side: Self.side, scale: displayScale) {
            Image(uiImage: still).resizable().scaledToFit()
        } else {
            set.preview.resizable().scaledToFill()
        }
    }
}
