import MetalKit
import SwiftUI

/// Coach Leo's story for each famous game: a line before the first move, and lines that show
/// as the key moves are played, keyed by the move's index in `ClassicGame.moves` (0 is White's
/// first move). Checked against the games' moves by FamousGameStoryTests.
enum FamousGameStory {
    struct Story {
        let opening: String
        let moments: [Int: String]
    }

    static let stories: [String: Story] = [
        "opera": Story(
            opening: "Paris, 1858. Paul Morphy plays in a box at the opera, against two noblemen thinking together.",
            moments: [18: "Morphy gives a knight away to open lines to the black king.",
                      24: "Now a rook. Every white piece is joining the attack.",
                      30: "The queen sacrifice! Black has to take it.",
                      32: "Mate with the last two pieces. Seventeen moves, and still the most loved game ever."]),
        "immortal": Story(
            opening: "London, 1851. A friendly game between Anderssen and Kieseritzky, soon called the Immortal Game.",
            moments: [20: "Anderssen leaves his bishop to be taken. He wants time, not material.",
                      35: "Black takes a rook. Anderssen does not even look at it.",
                      37: "And the second rook, with check.",
                      42: "And now the queen is given away.",
                      44: "Three small pieces mate the king. White gave up almost everything to win."]),
        "evergreen": Story(
            opening: "Berlin, 1852. Anderssen again, against Dufresne.",
            moments: [6: "The Evans Gambit: a pawn given for a fast attack.",
                      38: "A rook sacrifice rips open the king.",
                      40: "Then the queen goes too.",
                      46: "Two bishops finish it. An attack that never let go."]),
        "century": Story(
            opening: "New York, 1956. Bobby Fischer is 13 years old. His opponent, Donald Byrne, is a strong master.",
            moments: [21: "A knight jumps to the edge. It looks odd, but it is the start of a trap.",
                      33: "Fischer leaves his queen hanging, on purpose.",
                      35: "Byrne took the queen. Now Fischer's pieces start a windmill of checks.",
                      81: "Mate. A boy beat a master, and they called it the Game of the Century."]),
        "kasparov-topalov": Story(
            opening: "Wijk aan Zee, 1999. Garry Kasparov, the world champion, against Veselin Topalov.",
            moments: [46: "Kasparov gives up a whole rook to drag the king out.",
                      51: "The black king is pulled out of its home.",
                      61: "It runs across the board, but there is nowhere safe.",
                      86: "Topalov resigned. One of the greatest attacks ever played."]),
        "reti-tartakower": Story(
            opening: "Vienna, 1910. A short game every player should know.",
            moments: [16: "Réti gives his queen with check. The king must take it.",
                      18: "Double check! Two pieces give check at once, so the king can only run.",
                      20: "Mate, with the bishop on the very square where the queen died."]),
        "lasker-thomas": Story(
            opening: "London, 1912. Edward Lasker against George Thomas.",
            moments: [20: "Lasker gives his queen with check.",
                      21: "The king takes it, and now it has to walk.",
                      33: "Checked all the way down the board, the king lands on g1.",
                      34: "A quiet king move gives mate. The longest king hunt you'll ever see."]),
        "fischer-spassky-6": Story(
            opening: "Reykjavik, 1972, the world title match. Fischer almost always opens with the king's pawn.",
            moments: [0: "Not today. 1.c4, a surprise for everyone in the hall.",
                      74: "A rook for a knight breaks the wall around the king.",
                      80: "Spassky resigned, and then stood and clapped for his opponent."]),
        "rotlewi-rubinstein": Story(
            opening: "Łódź, 1907. Akiba Rubinstein has Black.",
            moments: [41: "Rubinstein puts his queen where a pawn can take it.",
                      43: "He lets the queen go and takes a knight instead.",
                      45: "Another piece offered. His bishops rake the white king.",
                      49: "Mate can't be stopped, and White resigned."]),
        "deepblue-kasparov-6": Story(
            opening: "New York, 1997. The last game of the match: Deep Blue, a computer, against the world champion.",
            moments: [14: "The machine gives a knight to break open the king.",
                      36: "Kasparov resigned after 19 moves. A computer had beaten the world champion in a match."]),
        "short-timman": Story(
            opening: "Tilburg, 1991. Nigel Short against Jan Timman.",
            moments: [61: "With queens on the board, White's king starts walking forward.",
                      66: "The king reaches g5 to help with mate. Timman resigned."]),
    ]

    static func line(for game: ClassicGame, at index: Int) -> String? {
        stories[game.id]?.moments[index]
    }

    static func opening(for game: ClassicGame) -> String {
        stories[game.id]?.opening ?? game.blurb
    }
}

/// Editorial plate metadata and exact climax vector coordinates for each of the 11 immortal games
/// displayed in the Monolith Meridian gallery.
struct FamousGamePlate {
    struct MoveVector: Equatable {
        let fromFile: Int // 0...7 (a...h)
        let fromRank: Int // 0...7 (8...1 top-to-bottom on White's perspective)
        let toFile: Int
        let toRank: Int
    }

    enum Sculpture {
        case crystalQueen
        case ribbonKnight
        case goldKing

        var assetName: String {
            switch self {
            case .crystalQueen: return "TransitionCrystalQueen"
            case .ribbonKnight: return "TransitionRibbonKnight"
            case .goldKing: return "TransitionGoldKing"
            }
        }
    }

    let plateNumber: String
    let location: String
    let titleLines: [String]
    let quote: String
    let climaxLines: [String]
    let sculpture: Sculpture
    let vectors: [MoveVector]

    static func plate(for game: ClassicGame, index: Int) -> FamousGamePlate {
        let romans = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI"]
        let num = index < romans.count ? romans[index] : "\(index + 1)"

        switch game.id {
        case "immortal":
            return FamousGamePlate(
                plateNumber: num, location: "LONDON",
                titleLines: ["The Immortal", "Game"],
                quote: "Three small pieces mate the king.",
                climaxLines: ["22. Qf6+!!", "22... Nxf6", "23. Be7#"],
                sculpture: .crystalQueen,
                vectors: [
                    MoveVector(fromFile: 5, fromRank: 5, toFile: 5, toRank: 2), // Qf3 -> f6
                    MoveVector(fromFile: 3, fromRank: 2, toFile: 4, toRank: 1), // Bd6 -> e7
                ]
            )
        case "evergreen":
            return FamousGamePlate(
                plateNumber: num, location: "BERLIN",
                titleLines: ["The Evergreen", "Game"],
                quote: "Two bishops finish an attack that never let go.",
                climaxLines: ["21. Qxd7+!!", "21... Kxd7", "24. Bxe7#"],
                sculpture: .crystalQueen,
                vectors: [
                    MoveVector(fromFile: 0, fromRank: 4, toFile: 3, toRank: 1), // Qa4 -> d7
                    MoveVector(fromFile: 0, fromRank: 5, toFile: 4, toRank: 1), // Ba3 -> e7
                ]
            )
        case "opera":
            return FamousGamePlate(
                plateNumber: num, location: "PARIS OPERA",
                titleLines: ["The Opera", "Game"],
                quote: "Mate with the last two pieces.",
                climaxLines: ["16. Qb8+!!", "16... Nxb8", "17. Rd8#"],
                sculpture: .crystalQueen,
                vectors: [
                    MoveVector(fromFile: 1, fromRank: 5, toFile: 1, toRank: 0), // Qb3 -> b8
                    MoveVector(fromFile: 3, fromRank: 7, toFile: 3, toRank: 0), // Rd1 -> d8
                ]
            )
        case "rotlewi-rubinstein":
            return FamousGamePlate(
                plateNumber: num, location: "ŁÓDŹ",
                titleLines: ["Rubinstein’s", "Immortal"],
                quote: "His bishops rake the white king until mate.",
                climaxLines: ["22... Rxc3!!", "23. gxh4", "23... Rd2!"],
                sculpture: .crystalQueen,
                vectors: [
                    MoveVector(fromFile: 2, fromRank: 0, toFile: 2, toRank: 5), // Rc8 -> c3
                    MoveVector(fromFile: 3, fromRank: 0, toFile: 3, toRank: 6), // Rd8 -> d2
                ]
            )
        case "reti-tartakower":
            return FamousGamePlate(
                plateNumber: num, location: "VIENNA",
                titleLines: ["Réti –", "Tartakower"],
                quote: "Mate on the very square where the queen died.",
                climaxLines: ["9. Qd8+!!", "9... Kxd8", "11. Bd8#"],
                sculpture: .crystalQueen,
                vectors: [
                    MoveVector(fromFile: 3, fromRank: 5, toFile: 3, toRank: 0), // Qd3 -> d8
                    MoveVector(fromFile: 6, fromRank: 3, toFile: 3, toRank: 0), // Bg5 -> d8
                ]
            )
        case "lasker-thomas":
            return FamousGamePlate(
                plateNumber: num, location: "LONDON",
                titleLines: ["The Fatal", "Attraction"],
                quote: "The longest king hunt you’ll ever see.",
                climaxLines: ["11. Qxh7+!!", "11... Kxh7", "18. Kd2#"],
                sculpture: .goldKing,
                vectors: [
                    MoveVector(fromFile: 7, fromRank: 3, toFile: 7, toRank: 1), // Qh5 -> h7
                    MoveVector(fromFile: 4, fromRank: 7, toFile: 3, toRank: 6), // Ke1 -> d2
                ]
            )
        case "century":
            return FamousGamePlate(
                plateNumber: num, location: "NEW YORK",
                titleLines: ["Game of the", "Century"],
                quote: "A 13-year-old leaves his queen hanging on purpose.",
                climaxLines: ["17... Be6!!", "18. Bxb6", "18... Bxc4+"],
                sculpture: .ribbonKnight,
                vectors: [
                    MoveVector(fromFile: 2, fromRank: 0, toFile: 4, toRank: 2), // Bc8 -> e6
                    MoveVector(fromFile: 4, fromRank: 2, toFile: 2, toRank: 4), // Be6 -> c4
                ]
            )
        case "fischer-spassky-6":
            return FamousGamePlate(
                plateNumber: num, location: "REYKJAVÍK",
                titleLines: ["The Standing", "Ovation"],
                quote: "Spassky resigned, then stood and clapped.",
                climaxLines: ["1. c4!", "38. Rxf6!", "41. Qf4!"],
                sculpture: .crystalQueen,
                vectors: [
                    MoveVector(fromFile: 5, fromRank: 5, toFile: 5, toRank: 2), // Rf3 -> f6
                    MoveVector(fromFile: 4, fromRank: 4, toFile: 5, toRank: 4), // Qe4 -> f4
                ]
            )
        case "short-timman":
            return FamousGamePlate(
                plateNumber: num, location: "TILBURG",
                titleLines: ["The King", "Walk"],
                quote: "With queens on, White’s king marches to g5.",
                climaxLines: ["31. Kh2!", "33. Kf4!", "34. Kg5!"],
                sculpture: .goldKing,
                vectors: [
                    MoveVector(fromFile: 7, fromRank: 6, toFile: 5, toRank: 4), // Kh2 -> f4
                    MoveVector(fromFile: 5, fromRank: 4, toFile: 6, toRank: 3), // Kf4 -> g5
                ]
            )
        case "deepblue-kasparov-6":
            return FamousGamePlate(
                plateNumber: num, location: "NEW YORK",
                titleLines: ["Man vs", "Machine"],
                quote: "A machine sacrifices a knight on move eight.",
                climaxLines: ["8. Nxe6!!", "18. Rxe7!", "19. c4!"],
                sculpture: .ribbonKnight,
                vectors: [
                    MoveVector(fromFile: 3, fromRank: 4, toFile: 4, toRank: 2), // Nd4 -> e6
                    MoveVector(fromFile: 4, fromRank: 7, toFile: 4, toRank: 1), // Re1 -> e7
                ]
            )
        case "kasparov-topalov":
            return FamousGamePlate(
                plateNumber: num, location: "WIJK AAN ZEE",
                titleLines: ["Kasparov’s", "Immortal"],
                quote: "He gives a whole rook to drag the king out.",
                climaxLines: ["24. Rxd4!!", "25. Re7+!", "44. Qxa7"],
                sculpture: .goldKing,
                vectors: [
                    MoveVector(fromFile: 3, fromRank: 7, toFile: 3, toRank: 4), // Rd1 -> d4
                    MoveVector(fromFile: 4, fromRank: 7, toFile: 4, toRank: 1), // Re1 -> e7
                ]
            )
        default:
            return FamousGamePlate(
                plateNumber: num, location: game.event.uppercased(),
                titleLines: [game.white, game.black],
                quote: game.blurb,
                climaxLines: ["\(game.moves.count / 2) moves", game.result],
                sculpture: .crystalQueen,
                vectors: [MoveVector(fromFile: 1, fromRank: 5, toFile: 1, toRank: 0)]
            )
        }
    }
}

/// Famous Games — Monolith Meridian (Alex, 2026-12-31):
/// Zero cards, zero boxes. One razor-thin vertical champagne-gold meridian divides the silent
/// column of historical years (1851–1999) from the exhibit chamber holding the 3D piece sculpture
/// (with a live Metal interior amber-smoke warp on the Smoked-Crystal Queen), Swiss museum plate
/// typography, a live self-drawing 8×8 inlaid climax diagram, and a flush `ENTER THEATER →` bar.
struct FamousGamesView: View {
    let theme: BoardTheme
    @State private var selectedID: String = "opera"
    @State private var watching: ClassicGame?
    @AppStorage("haptics") private var hapticsOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let obsidian = Color(hex: 0x090A0D)
    private static let ivory = Color(hex: 0xF6F2EA)
    private static let champagne = Color(hex: 0xECD291)
    private static let ivoryGold = Color(hex: 0xFFF4D3)

    private var games: [ClassicGame] { GrandmasterContent.shared.games.sorted { $0.year < $1.year } }

    private var selectedIndex: Int {
        games.firstIndex { $0.id == selectedID } ?? min(2, max(0, games.count - 1))
    }

    private var selectedGame: ClassicGame? {
        guard !games.isEmpty else { return nil }
        return games[selectedIndex]
    }

    var body: some View {
        ZStack {
            // Deep obsidian architectural veil over the room backdrop so typography and glass sculpture pop.
            Self.obsidian.opacity(0.92).ignoresSafeArea()

            if let game = selectedGame {
                let plate = FamousGamePlate.plate(for: game, index: selectedIndex)
                GeometryReader { geo in
                    let leftWidth = max(84, min(geo.size.width * 0.275, 118))
                    HStack(spacing: 0) {
                        meridianYearColumn(width: leftWidth, height: geo.size.height)
                        exhibitChamber(game: game, plate: plate, size: CGSize(width: geo.size.width - leftWidth, height: geo.size.height))
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
                .gesture(
                    DragGesture(minimumDistance: 36, coordinateSpace: .local)
                        .onEnded { value in
                            guard abs(value.translation.width) > abs(value.translation.height) else { return }
                            if value.translation.width < -36 {
                                stepSelection(by: 1)
                            } else if value.translation.width > 36 {
                                stepSelection(by: -1)
                            }
                        }
                )
            }
        }
        .fullScreenCover(item: $watching) { game in
            FamousGameTheater(game: game, theme: theme)
        }
    }

    private func select(_ game: ClassicGame) {
        guard selectedID != game.id else { return }
        if hapticsOn { UISelectionFeedbackGenerator().selectionChanged() }
        withAnimation(reduceMotion ? .easeOut(duration: 0.18) : .spring(response: 0.36, dampingFraction: 0.86)) {
            selectedID = game.id
        }
    }

    private func stepSelection(by delta: Int) {
        let next = selectedIndex + delta
        guard games.indices.contains(next) else { return }
        select(games[next])
    }

    // MARK: Left Column — Silent Historical Years & Vertical Gold Meridian

    private func meridianYearColumn(width: CGFloat, height: CGFloat) -> some View {
        ZStack(alignment: .trailing) {
            // Vertical champagne-gold meridian spine + travelling luminous filament
            MeridianSpineLine(reduceMotion: reduceMotion)
                .frame(width: 12)
                .offset(x: 6)

            // Silent vertical stack of all 11 historical years
            VStack(spacing: 0) {
                ForEach(Array(games.enumerated()), id: \.element.id) { idx, game in
                    let isSelected = idx == selectedIndex
                    Button {
                        select(game)
                    } label: {
                        HStack(spacing: 0) {
                            Spacer(minLength: 4)
                            Text(verbatim: String(game.year))
                                .font(isSelected
                                      ? .custom(CastleStyle.titleFont, size: 17, relativeTo: .headline)
                                      : .app(size: 12, weight: .medium).monospacedDigit())
                                .tracking(isSelected ? 1.2 : 0.6)
                                .foregroundStyle(isSelected ? Self.ivoryGold : Self.ivory.opacity(0.32))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .padding(.trailing, isSelected ? 16 : 14)

                            // Tick mark or glowing diamond + horizontal pointer tick right on the meridian edge
                            ZStack {
                                if isSelected {
                                    Rectangle()
                                        .fill(Self.champagne.opacity(0.68))
                                        .frame(width: 18, height: 0.9)
                                        .offset(x: 14)
                                    DiamondShape()
                                        .fill(Self.ivoryGold)
                                        .frame(width: 10, height: 10)
                                        .shadow(color: Self.champagne.opacity(0.85), radius: 7)
                                } else {
                                    Rectangle()
                                        .fill(Self.champagne.opacity(0.24))
                                        .frame(width: 6, height: 0.75)
                                        .offset(x: -3)
                                }
                            }
                            .frame(width: 10, height: 10)
                            .offset(x: 5)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(game.year), \(game.title)")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.top, 14)
            .padding(.bottom, 22)
        }
        .frame(width: width, height: height)
    }

    // MARK: Right Column — Exhibit Chamber (Sculpture + Plate Typography + Climax Blueprint + Flush CTA)

    private func exhibitChamber(game: ClassicGame, plate: FamousGamePlate, size: CGSize) -> some View {
        let sculptureH = max(180, min(size.height * 0.41, 318))
        let diagramSide = max(92, min(size.width * 0.42, 118))

        let chamberContent = VStack(alignment: .leading, spacing: 0) {
            // Upper sculpture showcase with subtle ambient golden spotlight & pedestal obsidian feather
            ZStack {
                RadialGradient(
                    colors: [Self.champagne.opacity(0.22), Self.champagne.opacity(0.06), .clear],
                    center: .center, startRadius: 8, endRadius: sculptureH * 0.56
                )
                .frame(height: sculptureH)

                MonolithSculptureView(sculpture: plate.sculpture, height: sculptureH, reduceMotion: reduceMotion)
                    .id(game.id)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
                    .overlay(alignment: .bottom) {
                        LinearGradient(
                            colors: [.clear, Self.obsidian.opacity(0.95)],
                            startPoint: .top, endPoint: .bottom
                        )
                        .frame(height: 44)
                        .allowsHitTesting(false)
                    }
            }
            .frame(maxWidth: .infinity)
            .frame(height: sculptureH)
            .contentShape(Rectangle())
            .onTapGesture { watching = game }

            // Swiss museum plate typography
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: "PLATE \(plate.plateNumber)  ·  \(plate.location)")
                    .font(.custom(CastleStyle.titleFont, size: 10.5, relativeTo: .caption2))
                    .tracking(2.4)
                    .foregroundStyle(Self.champagne)
                    .padding(.bottom, 2)

                Text(plate.titleLines.joined(separator: "\n"))
                    .font(.custom("CormorantGaramond-SemiBold", size: 36, relativeTo: .largeTitle))
                    .foregroundStyle(Self.ivory)
                    .lineSpacing(-6)
                    .fixedSize(horizontal: false, vertical: true)

                Text(verbatim: "\(game.white) vs \(game.black)")
                    .font(.app(size: 12.5, weight: .medium))
                    .foregroundStyle(Self.ivory.opacity(0.62))
                    .lineLimit(2)
                    .padding(.top, 4)

                Text(verbatim: "“\(plate.quote)”")
                    .font(.custom("CormorantGaramond-MediumItalic", size: 16, relativeTo: .subheadline))
                    .foregroundStyle(Self.ivory.opacity(0.76))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 1)
            }
            .padding(.horizontal, 22)
            .padding(.top, 4)
            .id("plate-\(game.id)")
            .transition(.opacity)

            // Live self-drawing 8×8 inlaid climax diagram + climax algebraic formula
            HStack(alignment: .top, spacing: 14) {
                ClimaxBlueprintGrid(vectors: plate.vectors, reduceMotion: reduceMotion)
                    .frame(width: diagramSide, height: diagramSide)
                    .id("grid-\(game.id)")

                VStack(alignment: .leading, spacing: 4) {
                    Text("CLIMAX")
                        .font(.custom(CastleStyle.titleFont, size: 9.5, relativeTo: .caption2))
                        .tracking(2.2)
                        .foregroundStyle(Self.champagne)
                        .padding(.bottom, 2)

                    ForEach(Array(plate.climaxLines.enumerated()), id: \.offset) { idx, line in
                        Text(verbatim: line)
                            .font(.app(size: idx == 1 ? 12.5 : 13.5, weight: idx == 0 ? .semibold : .medium).monospacedDigit())
                            .foregroundStyle(idx == 0 ? Self.ivoryGold : (idx == 1 ? Self.ivory.opacity(0.62) : Self.champagne))
                    }

                    Spacer(minLength: 4)

                    Text(verbatim: "\((game.moves.count + 1) / 2) moves · \(game.result.replacingOccurrences(of: "-", with: "–"))")
                        .font(.app(size: 10.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(Self.ivory.opacity(0.42))
                }
                .frame(height: typeSize.isAccessibilitySize ? nil : diagramSide, alignment: .topLeading)
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)

            Spacer(minLength: 14)

            // Flush architectural ENTER THEATER → bar (zero rounded box, hairline top/bottom gold rules)
            Button {
                watching = game
            } label: {
                EnterTheaterBar(reduceMotion: reduceMotion)
            }
            .buttonStyle(.plain)
            .padding(.trailing, 20)
            .padding(.bottom, 18)
            .accessibilityLabel("Enter Theater, watch \(game.title)")
        }

        return Group {
            if typeSize.isAccessibilitySize || size.height < 640 {
                ScrollView(showsIndicators: false) {
                    chamberContent
                        .frame(minHeight: size.height)
                }
            } else {
                chamberContent
                    .frame(width: size.width, height: size.height)
            }
        }
    }
}

// MARK: - Monolith Meridian Motion Components

/// Vertical champagne-gold meridian spine with a delicate travelling filament of light.
private struct MeridianSpineLine: View {
    let reduceMotion: Bool
    private static let champagne = Color(hex: 0xECD291)
    private static let ivoryGold = Color(hex: 0xFFF4D3)

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: reduceMotion)) { context in
            let t = reduceMotion ? 0.0 : context.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                let x = size.width * 0.5
                var spine = Path()
                spine.move(to: CGPoint(x: x, y: 8))
                spine.addLine(to: CGPoint(x: x, y: size.height - 16))
                ctx.stroke(spine, with: .color(Self.champagne.opacity(0.40)), lineWidth: 0.9)

                guard !reduceMotion, size.height > 80 else { return }
                let span = size.height - 40
                let pulseY = 16 + (t * 84).truncatingRemainder(dividingBy: span)
                var seg = Path()
                seg.move(to: CGPoint(x: x, y: max(8, pulseY - 26)))
                seg.addLine(to: CGPoint(x: x, y: min(size.height - 16, pulseY + 26)))
                ctx.stroke(
                    seg,
                    with: .linearGradient(
                        Gradient(colors: [.clear, Self.ivoryGold.opacity(0.82), .clear]),
                        startPoint: CGPoint(x: x, y: pulseY - 26),
                        endPoint: CGPoint(x: x, y: pulseY + 26)
                    ),
                    lineWidth: 1.8
                )
            }
        }
        .allowsHitTesting(false)
    }
}

/// Photorealistic 3D piece sculpture with a runtime-compiled Metal `MTKView` shader animating
/// the real darker-amber interior smoke inside the Smoked-Crystal Queen behind locked glass highlights.
private struct MonolithSculptureView: View {
    let sculpture: FamousGamePlate.Sculpture
    let height: CGFloat
    let reduceMotion: Bool

    @State private var startedAt = Date.now

    var body: some View {
        if sculpture == .crystalQueen, !reduceMotion, MTLCreateSystemDefaultDevice() != nil {
            CrystalSmokeMetalView(imageName: sculpture.assetName)
                .aspectRatio(314.0 / 700.0, contentMode: .fit)
                .frame(height: height * 0.94)
        } else {
            TimelineView(.animation(minimumInterval: 1 / 60, paused: reduceMotion)) { context in
                let elapsed = reduceMotion ? 0.0 : context.date.timeIntervalSince(startedAt)
                let glow = reduceMotion ? 0.14 : (0.12 + 0.08 * (0.5 + 0.5 * sin(elapsed * 1.4)))
                Image(sculpture.assetName)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(height: height * 0.94)
                    .shadow(color: Color(hex: 0xECD291).opacity(glow), radius: 20)
            }
        }
    }
}

/// Runtime-compiled Metal view (matching BroadcastWeatherShader's zero-toolchain pattern) that
/// warps ONLY the real darker-amber interior smoke inside the Smoked-Crystal Queen while keeping
/// the outer crystal walls and neutral white/silver specular highlights locked cleanly in front.
private struct CrystalSmokeMetalView: UIViewRepresentable {
    let imageName: String

    func makeCoordinator() -> Coordinator { Coordinator(imageName: imageName) }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        view.isOpaque = false
        view.backgroundColor = .clear
        view.layer.backgroundColor = UIColor.clear.cgColor
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = true
        view.preferredFramesPerSecond = 60
        view.enableSetNeedsDisplay = false
        view.isPaused = false
        view.delegate = context.coordinator
        context.coordinator.setup(on: view)
        return view
    }

    func updateUIView(_ uiView: MTKView, context: Context) {}

    final class Coordinator: NSObject, MTKViewDelegate {
        private let imageName: String
        private var queue: MTLCommandQueue?
        private var pipeline: MTLRenderPipelineState?
        private var texture: MTLTexture?
        private var startedAt = CACurrentMediaTime()

        private static let shaderSource = """
        #include <metal_stdlib>
        using namespace metal;

        struct VertexOut {
            float4 pos [[position]];
            float2 uv;
        };

        vertex VertexOut smokeQuadVertex(uint vid [[vertex_id]]) {
            const float2 positions[4] = {
                float2(-1.0, -1.0),
                float2( 1.0, -1.0),
                float2(-1.0,  1.0),
                float2( 1.0,  1.0)
            };
            const float2 uvs[4] = {
                float2(0.0, 1.0),
                float2(1.0, 1.0),
                float2(0.0, 0.0),
                float2(1.0, 0.0)
            };
            VertexOut out;
            out.pos = float4(positions[vid], 0.0, 1.0);
            out.uv = uvs[vid];
            return out;
        }

        fragment float4 crystalSmokeFragment(
            VertexOut in [[stage_in]],
            texture2d<float> tex [[texture(0)]],
            constant float &time [[buffer(0)]]
        ) {
            constexpr sampler s(coord::normalized, filter::linear, address::clamp_to_edge);
            float2 uv = in.uv;
            float4 orig = tex.sample(s, uv);
            if (orig.a < 0.01) {
                return orig;
            }

            // 1. Strict hollow interior chamber envelope (protects crown, collar rim, pedestal, and outer rim).
            float vTop = smoothstep(0.36, 0.45, uv.y);
            float vBot = smoothstep(0.80, 0.70, uv.y);
            float cxDist = abs(uv.x - 0.50) / 0.24;
            float hEnv = 1.0 - smoothstep(0.42, 0.98, cxDist);

            // Erode well inside the silhouette using 4 neighbor alpha probes so outer glass edge stays locked.
            float2 probe = float2(0.058, 0.028);
            float minAlpha = min(
                min(tex.sample(s, uv + float2(probe.x, 0.0)).a,
                    tex.sample(s, uv - float2(probe.x, 0.0)).a),
                min(tex.sample(s, uv + float2(0.0, probe.y)).a,
                    tex.sample(s, uv - float2(0.0, probe.y)).a)
            );
            float insideEdge = smoothstep(0.55, 0.95, minAlpha);
            float interior = vTop * vBot * hEnv * insideEdge;

            if (interior <= 0.001) {
                return orig;
            }

            // 2. Optically separate real darker-amber smoke pixels from neutral white/silver glass highlights.
            float3 unpremul = orig.rgb / max(orig.a, 0.001);
            float warmth = unpremul.r - unpremul.b;
            float lum = dot(unpremul, float3(0.299, 0.587, 0.114));

            float smokeHue = smoothstep(0.035, 0.14, warmth);
            float isGlassSpecular = smoothstep(0.56, 0.74, lum) * smoothstep(0.16, 0.05, warmth);

            float warpWeight = interior * (0.28 + 0.72 * smokeHue) * (1.0 - isGlassSpecular);
            if (warpWeight <= 0.001) {
                return orig;
            }

            // 3. Organic twisting & billowing fluid curl displacement field inside the hollow stem.
            float phase = time * 1.05;
            float dyWave = uv.y * 16.0;
            float dxWave = uv.x * 12.0;

            float dx = (
                sin(dyWave - phase * 2.0) * 0.044
                + cos(dyWave * 0.65 + dxWave * 0.5 + phase) * 0.022
            ) * warpWeight;

            float dy = (
                cos(dyWave * 0.85 - phase * 2.0 + dxWave * 0.45) * 0.017
                + sin(dxWave * 0.9 - phase) * 0.008
            ) * warpWeight;

            float4 warped = tex.sample(s, clamp(uv - float2(dx, dy), 0.001, 0.999));

            // Subtle warm internal caustics modulation on the moving darker-amber smoke.
            float shimmer = 1.0 + 0.13 * sin(uv.y * 18.0 - phase * 2.0 + uv.x * 9.0) * warpWeight;
            warped.r = clamp(warped.r * shimmer, 0.0, orig.a);
            warped.g = clamp(warped.g * (0.985 + 0.015 * shimmer), 0.0, orig.a);
            warped.b = clamp(warped.b * (0.96 + 0.04 * shimmer), 0.0, orig.a);

            // 4. Re-lock neutral exterior glass highlights cleanly ON TOP of the moving interior smoke.
            float4 result = mix(warped, orig, isGlassSpecular * 0.88);
            result.a = orig.a;
            return result;
        }
        """

        init(imageName: String) {
            self.imageName = imageName
        }

        func setup(on view: MTKView) {
            guard let device = view.device else { return }
            queue = device.makeCommandQueue()
            do {
                let library = try device.makeLibrary(source: Self.shaderSource, options: nil)
                let desc = MTLRenderPipelineDescriptor()
                desc.vertexFunction = library.makeFunction(name: "smokeQuadVertex")
                desc.fragmentFunction = library.makeFunction(name: "crystalSmokeFragment")
                desc.colorAttachments[0].pixelFormat = view.colorPixelFormat
                desc.colorAttachments[0].isBlendingEnabled = true
                desc.colorAttachments[0].rgbBlendOperation = .add
                desc.colorAttachments[0].alphaBlendOperation = .add
                desc.colorAttachments[0].sourceRGBBlendFactor = .one
                desc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
                desc.colorAttachments[0].sourceAlphaBlendFactor = .one
                desc.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
                pipeline = try device.makeRenderPipelineState(descriptor: desc)
            } catch {
                pipeline = nil
            }
            texture = loadPremultipliedTexture(named: imageName, device: device)
        }

        private func loadPremultipliedTexture(named name: String, device: MTLDevice) -> MTLTexture? {
            guard let cgImage = UIImage(named: name)?.cgImage else { return nil }
            let width = cgImage.width
            let height = cgImage.height
            let bytesPerRow = width * 4
            var data = [UInt8](repeating: 0, count: height * bytesPerRow)
            guard let ctx = CGContext(
                data: &data,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ) else { return nil }
            ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

            let desc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba8Unorm,
                width: width,
                height: height,
                mipmapped: false
            )
            desc.usage = [.shaderRead]
            guard let tex = device.makeTexture(descriptor: desc) else { return nil }
            tex.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: data, bytesPerRow: bytesPerRow)
            return tex
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        func draw(in view: MTKView) {
            guard let pipeline,
                  let texture,
                  let queue,
                  let descriptor = view.currentRenderPassDescriptor,
                  let drawable = view.currentDrawable,
                  let buffer = queue.makeCommandBuffer(),
                  let encoder = buffer.makeRenderCommandEncoder(descriptor: descriptor)
            else { return }

            var elapsed = Float(CACurrentMediaTime() - startedAt)
            encoder.setRenderPipelineState(pipeline)
            encoder.setFragmentTexture(texture, index: 0)
            encoder.setFragmentBytes(&elapsed, length: MemoryLayout<Float>.size, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            encoder.endEncoding()
            buffer.present(drawable)
            buffer.commit()
        }
    }
}

/// Inlaid dark-walnut & obsidian 8×8 climax blueprint where the game's decisive sacrifice and
/// mate vectors draw themselves sequentially in molten champagne gold.
private struct ClimaxBlueprintGrid: View {
    let vectors: [FamousGamePlate.MoveVector]
    let reduceMotion: Bool

    private static let lightSquare = Color(red: 0.173, green: 0.133, blue: 0.094) // #2C2218 dark inlaid walnut
    private static let darkSquare = Color(red: 0.071, green: 0.063, blue: 0.075)  // #121013 obsidian
    private static let champagne = Color(hex: 0xECD291)
    private static let ivoryGold = Color(hex: 0xFFF4D3)

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: reduceMotion)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let cycle = reduceMotion ? 0.99 : (t.truncatingRemainder(dividingBy: 3.2) / 3.2)

            Canvas { ctx, size in
                let sq = min(size.width, size.height) / 8.0
                let boardRect = CGRect(x: 0, y: 0, width: sq * 8, height: sq * 8)

                // 8×8 inlaid dark walnut & obsidian squares
                for r in 0..<8 {
                    for f in 0..<8 {
                        let rect = CGRect(x: CGFloat(f) * sq, y: CGFloat(r) * sq, width: sq + 0.3, height: sq + 0.3)
                        ctx.fill(Path(rect), with: .color((r + f).isMultiple(of: 2) ? Self.lightSquare : Self.darkSquare))
                    }
                }

                // Hairline gold outer bezel
                ctx.stroke(Path(boardRect.insetBy(dx: 0.5, dy: 0.5)), with: .color(Self.champagne.opacity(0.46)), lineWidth: 1)

                func squareCenter(_ f: Int, _ r: Int) -> CGPoint {
                    CGPoint(x: (CGFloat(f) + 0.5) * sq, y: (CGFloat(r) + 0.5) * sq)
                }

                // Vector 1 (0.00 -> 0.42): The Sacrifice
                if let first = vectors.first {
                    let u1 = min(1.0, cycle / 0.42)
                    let p0 = squareCenter(first.fromFile, first.fromRank)
                    let p1 = squareCenter(first.toFile, first.toRank)
                    let cur = CGPoint(x: p0.x + (p1.x - p0.x) * u1, y: p0.y + (p1.y - p0.y) * u1)

                    if u1 > 0.78 {
                        let hl = CGRect(x: CGFloat(first.toFile) * sq, y: CGFloat(first.toRank) * sq, width: sq, height: sq)
                        ctx.fill(Path(hl), with: .color(Self.champagne.opacity(0.28 * ((u1 - 0.78) / 0.22))))
                    }
                    var line = Path()
                    line.move(to: p0)
                    line.addLine(to: cur)
                    ctx.stroke(line, with: .color(Self.ivoryGold), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    ctx.stroke(Path(ellipseIn: CGRect(x: p0.x - 3, y: p0.y - 3, width: 6, height: 6)),
                               with: .color(Self.ivoryGold), lineWidth: 1.2)
                    ctx.fill(Path(ellipseIn: CGRect(x: cur.x - 4, y: cur.y - 4, width: 8, height: 8)),
                             with: .color(Self.ivoryGold))
                }

                // Vector 2 (0.46 -> 0.82): The Decisive Follow-Up / Checkmate
                if vectors.count > 1, cycle > 0.46 {
                    let second = vectors[1]
                    let u2 = min(1.0, (cycle - 0.46) / 0.34)
                    let p0 = squareCenter(second.fromFile, second.fromRank)
                    let p1 = squareCenter(second.toFile, second.toRank)
                    let cur = CGPoint(x: p0.x + (p1.x - p0.x) * u2, y: p0.y + (p1.y - p0.y) * u2)

                    var line = Path()
                    line.move(to: p0)
                    line.addLine(to: cur)
                    ctx.stroke(line, with: .color(Self.champagne.opacity(0.88)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))

                    if u2 >= 0.99 {
                        let hl = CGRect(x: CGFloat(second.toFile) * sq, y: CGFloat(second.toRank) * sq, width: sq, height: sq)
                        ctx.fill(Path(hl), with: .color(Self.champagne.opacity(0.30)))
                        let pulse = reduceMotion ? 4.5 : (4.5 + 2.4 * sin(t * 6.0))
                        ctx.stroke(Path(ellipseIn: CGRect(x: cur.x - pulse, y: cur.y - pulse, width: pulse * 2, height: pulse * 2)),
                                   with: .color(Self.ivoryGold), lineWidth: 1.5)
                    } else {
                        ctx.fill(Path(ellipseIn: CGRect(x: cur.x - 3, y: cur.y - 3, width: 6, height: 6)),
                                 with: .color(Self.champagne))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Flush architectural `ENTER THEATER →` bar bordered only by top and bottom hairline gold rules.
private struct EnterTheaterBar: View {
    let reduceMotion: Bool
    private static let champagne = Color(hex: 0xECD291)
    private static let ivoryGold = Color(hex: 0xFFF4D3)

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: reduceMotion)) { context in
            let shift = reduceMotion ? 0.0 : sin(context.date.timeIntervalSinceReferenceDate * 2.6) * 2.5
            VStack(spacing: 0) {
                Rectangle().fill(Self.champagne.opacity(0.52)).frame(height: 0.9)
                HStack {
                    Text("ENTER THEATER")
                        .font(.custom(CastleStyle.titleFont, size: 12, relativeTo: .subheadline))
                        .tracking(3.0)
                        .foregroundStyle(Self.ivoryGold)
                    Spacer()
                    Image(systemName: "arrow.right")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Self.ivoryGold)
                        .offset(x: shift)
                }
                .padding(.leading, 22)
                .padding(.trailing, 8)
                .frame(height: 44)
                Rectangle().fill(Self.champagne.opacity(0.24)).frame(height: 0.75)
            }
            .contentShape(Rectangle())
        }
    }
}

private struct DiamondShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        p.closeSubpath()
        return p
    }
}

/// Plays a famous game by itself, a move every little while, with Leo's story under the board.
/// Pause, step back and forward, or start again.
@MainActor
@Observable
final class FamousGamePlayer {
    let game: ClassicGame
    private(set) var board = FamousGamePlayer.freshBoard()
    /// How many moves are on the board.
    private(set) var index = 0
    private(set) var playing = false
    private(set) var story: String
    @ObservationIgnored private var task: Task<Void, Never>?

    /// Time between moves; longer after a story line, so it can be read.
    static let pace: Duration = .milliseconds(1100)
    static let storyPause: Duration = .milliseconds(3200)

    init(game: ClassicGame) {
        self.game = game
        story = FamousGameStory.opening(for: game)
    }

    deinit {
        task?.cancel()
    }

    var finished: Bool { index >= game.moves.count }

    private static func freshBoard() -> GameModel {
        let model = GameModel()
        model.humanColors = []
        return model
    }

    func play() {
        if finished { restart() }
        playing = true
        task?.cancel()
        // A game whose first move has a story line of its own: the opening words stay up
        // long enough to read before that line takes their place.
        let opensWithStory = index == 0 && FamousGameStory.line(for: game, at: 0) != nil
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(for: Spoken.pace(opensWithStory ? FamousGamePlayer.storyPause : .milliseconds(700),
                                                   after: self?.story ?? ""))
            while let self, !Task.isCancelled, !self.finished {
                let told = self.stepForward(sound: true)
                // VoiceOver says the move, and then the story it brought.
                try? await Task.sleep(for: told
                    ? Spoken.pace(FamousGamePlayer.storyPause, after: self.story) + Spoken.pace(.zero)
                    : Spoken.pace(FamousGamePlayer.pace))
            }
            guard !Task.isCancelled else { return }
            self?.playing = false
        }
    }

    func pause() {
        task?.cancel()
        task = nil
        playing = false
    }

    func restart() {
        pause()
        board = Self.freshBoard()
        index = 0
        story = FamousGameStory.opening(for: game)
    }

    /// Plays the next move; true when it brought a story line.
    @discardableResult
    func stepForward(sound: Bool = true) -> Bool {
        guard !finished else { return false }
        board.playEngineMove(game.moves[index])
        if sound { MoveSound.play(in: board) }
        let played = index
        index += 1
        if let line = FamousGameStory.line(for: game, at: played) {
            story = line
            return true
        }
        if finished { story = ending }
        return false
    }

    /// Takes back one move by playing the game again up to the move before.
    func stepBack() {
        guard index > 0 else { return }
        pause()
        let target = index - 1
        board = Self.freshBoard()
        index = 0
        story = FamousGameStory.opening(for: game)
        while index < target { stepForward(sound: false) }
    }

    private var ending: String {
        switch game.result {
        case "1-0": return "\(game.white) wins."
        case "0-1": return "\(game.black) wins."
        default: return "A draw."
        }
    }

    func cancel() {
        pause()
    }
}

struct FamousGameTheater: View {
    let game: ClassicGame
    let theme: BoardTheme
    /// Opens the position on the board in Analyze. Set from Home's game of the day.
    var explore: ((String) -> Void)?
    @State private var player: FamousGamePlayer
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    init(game: ClassicGame, theme: BoardTheme, explore: ((String) -> Void)? = nil) {
        self.game = game
        self.theme = theme
        self.explore = explore
        _player = State(initialValue: FamousGamePlayer(game: game))
    }

    var body: some View {
        GeometryReader { geo in
            let side = max(200, min(geo.size.width - TrainingBoardView.sideRoom, geo.size.height - 330))
            VStack(spacing: 0) {
                RoomHeader(title: game.title, subtitle: game.playedAt) { dismiss() }
                ScrollView {
                    VStack(spacing: 12) {
                        TrainerBoard(game: player.board, theme: theme, side: side, flipped: game.hero == .black)
                        RoomMessage(text: player.story, tone: .coach, theme: theme)
                            .padding(.horizontal, 16)
                        controls
                            .padding(.horizontal, 16)
                        Text(player.index == 0 ? "Start" : "Move \((player.index + 1) / 2) of \((game.moves.count + 1) / 2)")
                            .font(.app(.caption).monospacedDigit())
                            .foregroundStyle(.quiet)
                        if let explore {
                            Button {
                                player.pause()
                                explore(player.board.fen)
                            } label: {
                                Label("Explore in Analyze", systemImage: "magnifyingglass").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(TrainingButtonStyle(theme: theme, prominent: false))
                            .padding(.horizontal, 16)
                        }
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                    .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .frame(width: geo.size.width)
        }
        .background { TrainingBackdrop(theme: theme) }
        // Its own scheme, so the title reads on the board's backdrop (it opens from a dark room).
        .screenScheme(theme)
        .onAppear { player.play() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { player.pause() }
        }
        .onDisappear { player.cancel() }
    }

    private var controls: some View {
        HStack(spacing: 10) {
            Button { player.stepBack() } label: {
                Image(systemName: "backward.frame.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(TrainingButtonStyle(theme: theme, prominent: false))
            .disabled(player.index == 0)
            .accessibilityLabel("Back one move")
            Button {
                player.playing ? player.pause() : player.play()
            } label: {
                Label(player.playing ? "Pause" : player.finished ? "Watch again" : "Play",
                      systemImage: player.playing ? "pause.fill" : player.finished ? "arrow.counterclockwise" : "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(TrainingButtonStyle(theme: theme))
            Button {
                player.pause()
                player.stepForward()
            } label: {
                Image(systemName: "forward.frame.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(TrainingButtonStyle(theme: theme, prominent: false))
            .disabled(player.finished)
            .accessibilityLabel("Next move")
        }
    }
}
