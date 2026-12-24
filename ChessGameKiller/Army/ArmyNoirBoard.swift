import ChessKit
import SwiftUI

/// The army on two ranks of the Noir board, as it lines up for a game: Noir's own marble
/// (`sculpted-squares-noir`, its two nearest ranks), the app's Floating Cut-out pieces with
/// their soft shadows, and Noir's dark frame with its fine champagne line, the board the game
/// and the small boards wear. Always Noir, whatever board Settings picks (Alex, 2026-12-14).
struct ArmyNoirBoard: View {
    /// Top row first, files a to h.
    let rows: [[ArmySlot]]
    let color: Piece.Color
    /// The piece that shines gold.
    let focused: ArmySlot
    let tap: (ArmySlot) -> Void
    @Environment(ArmyStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let gold = Color(red: 0.95, green: 0.81, blue: 0.48)

    var body: some View {
        let frame = RoundedRectangle(cornerRadius: 9, style: .continuous)
        squares
            .padding(4)
            .overlay {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .strokeBorder(LiveGameBoard.champagne.opacity(0.55), lineWidth: 0.75)
            }
            .padding(8)
            .background {
                frame.fill(LinearGradient(colors: [Color(hex: 0x1C1C1F), Color(hex: 0x0E0E10)],
                                          startPoint: .top, endPoint: .bottom))
            }
            .overlay { frame.strokeBorder(Color.white.opacity(0.07), lineWidth: 0.75) }
            .shadow(color: .black.opacity(0.45), radius: 14, y: 8)
    }

    private var squares: some View {
        let files = CGFloat(rows.first?.count ?? 8)
        return GeometryReader { geo in
            let cell = geo.size.width / files
            ZStack(alignment: .topLeading) {
                // Noir's stone, its last two ranks: a dark square in the near left corner, as on the board.
                Image("sculpted-squares-noir")
                    .resizable()
                    .interpolation(.high)
                    .frame(width: cell * 8, height: cell * 8)
                    .offset(y: -cell * 6)
                    .frame(width: geo.size.width, height: cell * CGFloat(rows.count), alignment: .topLeading)
                    .clipped()
                    // The six ranks cut away are out of sight only: they would still take the touches
                    // meant for what stands above the board, the quest's button.
                    .allowsHitTesting(UserDefaults.standard.string(forKey: "noirBlocks") == "YES") // TEMPORARY: NO in the fix
                VStack(spacing: 0) {
                    ForEach(rows.indices, id: \.self) { row in
                        HStack(spacing: 0) {
                            ForEach(rows[row]) { slot in square(slot, cell: cell) }
                        }
                    }
                }
            }
        }
        .aspectRatio(files / CGFloat(rows.count), contentMode: .fit)
    }

    private func square(_ slot: ArmySlot, cell: CGFloat) -> some View {
        let record = store.record(for: slot)
        let piece = Piece(slot.kind, color: color, square: .a1)
        let captor = store.captor(of: slot)
        let lit = slot == focused
        let size = cell * 0.88
        return Button { tap(slot) } label: {
            ZStack {
                if lit {
                    Rectangle()
                        .fill(RadialGradient(colors: [Self.gold.opacity(0.32), Self.gold.opacity(0.06)],
                                             center: .center, startRadius: 0, endRadius: cell * 0.7))
                    Rectangle().strokeBorder(Self.gold, lineWidth: 2)
                }
                Self.cutout(piece, size: size, heirloom: store.heirloom(for: slot), shadow: true)
                    .modifier(VeteranAura(rank: record.rank, piece: piece, theme: .noir, size: size, onBoard: false))
                    .opacity(captor == nil ? 1 : 0.35)
                    .scaleEffect(lit && !reduceMotion ? 1.06 : 1)
                    .overlay(alignment: .bottomTrailing) {
                        if let captor {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(captor.rival.ink(on: .noir))
                                .padding(3)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                    }
            }
            .frame(width: cell, height: cell)
            .contentShape(Rectangle())
            .animation(.snappy(duration: 0.25), value: lit)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(record.name ?? slot.title), \(slot.title), \(record.rank.title), \(record.wins == 1 ? "1 win" : "\(record.wins) wins")\(captor.map { ", held by \($0.rival.name)" } ?? "")")
            .accessibilityAddTraits(lit ? .isSelected : [])
            .accessibilityIdentifier("armySquare-\(slot.rawValue)")
        }
        .buttonStyle(.plain)
    }

    /// A Floating Cut-out, as the flat board draws it: with its soft shadow down and to the
    /// right when it stands on the board, and the marks of its history on it.
    @ViewBuilder
    static func cutout(_ piece: Piece, size: CGFloat, heirloom: Heirloom?, shadow: Bool = false) -> some View {
        let name = SculptedFlatSet.pictureName(piece.kind, color: piece.color)
        ZStack {
            if shadow {
                Image(decorative: SculptedFlatSet.shadowName(piece.kind))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: size, height: size)
                    .opacity(0.6)
                    .offset(x: size * CGFloat(SculptedFlatSet.shadowOffset.x),
                            y: size * CGFloat(SculptedFlatSet.shadowOffset.y))
            }
            Image(decorative: name)
                .resizable()
                .interpolation(.high)
                .antialiased(true)
                .frame(width: size, height: size)
                .heirloomMarks(heirloom, imageName: name, piece: piece)
        }
        .frame(width: size, height: size)
    }
}
