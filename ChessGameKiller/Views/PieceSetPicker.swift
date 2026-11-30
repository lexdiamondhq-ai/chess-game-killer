import SwiftUI

/// Settings > Pieces: one small tile, the size of the App icon ones, showing one king of the set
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

    /// How far the hand has been dragged, in tiles (positive: toward the earlier sets).
    @State private var drag: CGFloat = 0
    /// Whether the finger on the hand is going sideways (a swipe) or up and down (a scroll of Settings).
    @State private var sideways: Bool?

    /// The front tile's side: a little larger than an App icon tile (66), as the one thing shown.
    private static let side: CGFloat = 76
    /// How far apart two neighbors stand in the fan.
    private static let step: Angle = .degrees(13)
    /// The point the cards turn about, far below the tile, as a hand of cards does.
    private static let pivot = UnitPoint(x: 0.5, y: 2.6)
    /// How far a finger travels to turn the hand by one tile.
    private static let travel: CGFloat = 70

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
            .onChanged { value in
                // The page scrolls under a finger going up or down; only a sideways one turns the hand.
                if sideways == nil {
                    sideways = abs(value.translation.width) > abs(value.translation.height)
                }
                guard sideways == true else { return }
                var moved = value.translation.width / Self.travel
                // Past either end it gives a little and no more.
                let low = CGFloat(index) - CGFloat(sets.count - 1)
                let high = CGFloat(index)
                if moved > high { moved = high + (moved - high) * 0.25 }
                if moved < low { moved = low + (moved - low) * 0.25 }
                drag = moved
            }
            .onEnded { value in
                defer { sideways = nil }
                guard sideways == true else { return }
                let flung = value.predictedEndTranslation.width / Self.travel
                let target = Int((CGFloat(index) - flung).rounded())
                let landing = min(max(target, 0), sets.count - 1)
                // The hand turns from where the finger left it to the new tile in one movement.
                let from = CGFloat(index) - drag
                var quiet = Transaction()
                quiet.disablesAnimations = true
                withTransaction(quiet) {
                    selection = sets[landing]
                    drag = CGFloat(landing) - from
                }
                withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) { drag = 0 }
            }
    }

    /// One card of the hand: in front it is the set's king, turning; behind, a still of it, smaller
    /// and dimmer the further round it sits.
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
        .rotationEffect(.degrees(Self.step.degrees * Double(offset)), anchor: Self.pivot)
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
        } else if let still = PieceSetShowcaseScene.still(of: look, side: Self.side, scale: displayScale) {
            Image(uiImage: still).resizable().scaledToFit()
        } else {
            set.preview.resizable().scaledToFill()
        }
    }
}
