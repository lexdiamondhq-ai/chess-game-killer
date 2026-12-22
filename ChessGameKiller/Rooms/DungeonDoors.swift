import SwiftUI

/// The Dungeon's cells as stone doors, three to a row (Alex's pick A, 2026-12-22: today's door
/// glows, and a door you escaped stands open). They were nine small grey locks in one line, with
/// half an empty page under them. A tap on today's door goes in, as its button does.
struct DungeonDoors: View {
    let cells: [EndgameStudy]
    let today: EndgameStudy?
    let escaped: Set<EndgameStudy.ID>
    let enter: (EndgameStudy) -> Void

    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 14), count: 3)

    var body: some View {
        LazyVGrid(columns: Self.columns, spacing: 12) {
            ForEach(Array(cells.enumerated()), id: \.element.id) { index, cell in
                let isToday: Bool = cell == today
                let door = DungeonDoor(number: index + 1, isOpen: escaped.contains(cell.id), isToday: isToday)
                    .frame(maxWidth: 107)
                if isToday {
                    Button { enter(cell) } label: { door.contentShape(Rectangle()) }
                        .buttonStyle(HomeStagePress())
                } else {
                    door
                }
            }
        }
        // One thing to say about them all: the card above names today's cell and goes in.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(cells.filter { escaped.contains($0.id) }.count) of \(cells.count) cells escaped")
    }
}

/// One cell's door: planks and iron in a stone arch, with its number. Open, it stands ajar on a
/// warm light; today's is framed in gold, with that light in its window. Drawn in code, in units
/// of a hundredth of its width.
struct DungeonDoor: View {
    let number: Int
    let isOpen: Bool
    let isToday: Bool

    var body: some View {
        GeometryReader { geo in
            let unit: CGFloat = geo.size.width / 100
            let doorway = DoorArch(inset: 17)
            ZStack {
                stone(unit)
                ZStack {
                    light(unit)
                        .opacity(isOpen ? 1 : 0)
                    DoorLeaf(numeral: numeral(unit, ink: leafInk), isOpen: isOpen, isToday: isToday, unit: unit)
                        .frame(width: 66 * unit, height: 98 * unit)
                        .rotation3DEffect(.degrees(isOpen ? 72 : 0), axis: (x: 0, y: 1, z: 0),
                                          anchor: .bottomLeading, perspective: 0.45)
                        .position(x: 50 * unit, y: 63 * unit)
                    // The door is set back in the wall, in its shade.
                    doorway.stroke(Color.black.opacity(0.6), lineWidth: 5 * unit)
                        .blur(radius: 2 * unit)
                }
                .clipShape(doorway)
            }
        }
        .aspectRatio(100 / 114, contentMode: .fit)
        .shadow(color: CastleStyle.gold.opacity(isToday ? 0.42 : 0), radius: 10)
    }

    /// The arch of cut stone: grey, warm where a cell stands open, gold today.
    private func stone(_ unit: CGFloat) -> some View {
        let colors: [Color] = isToday ? [Color(hex: 0xF1D28C), Color(hex: 0xB07F35), Color(hex: 0xD9AE62)]
            : isOpen ? [Color(hex: 0xA98350), Color(hex: 0x604626), Color(hex: 0x7E5D31)]
            : [Color(hex: 0x6D655C), Color(hex: 0x3B3631), Color(hex: 0x4A443E)]
        return DoorArch(inset: 10)
            .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                DoorJoints().stroke(Color.black.opacity(0.42), lineWidth: unit)
            }
            .overlay {
                DoorArch(inset: 10.5)
                    .stroke(LinearGradient(colors: [.white.opacity(isToday ? 0.55 : 0.2), .clear],
                                           startPoint: .top, endPoint: .center), lineWidth: 0.8 * unit)
            }
    }

    /// Out of the cell, with the number on it.
    private func light(_ unit: CGFloat) -> some View {
        RadialGradient(stops: [.init(color: Color(hex: 0xFFE7AE), location: 0),
                               .init(color: Color(hex: 0xD99E4B), location: 0.45),
                               .init(color: Color(hex: 0x4E2B12), location: 1)],
                       center: UnitPoint(x: 0.56, y: 0.5), startRadius: 0, endRadius: 78 * unit)
            .overlay {
                numeral(unit, ink: Color(hex: 0x2A1808))
                    .position(x: 60 * unit, y: 78 * unit)
            }
    }

    private var leafInk: Color { isToday ? Color(hex: 0xF6DEA3) : Color(hex: 0xA59B8D) }

    private func numeral(_ unit: CGFloat, ink: Color) -> Text {
        let text: String = Self.roman(number)
        return Text(text)
            .font(.custom(CastleStyle.titleFont, fixedSize: (text.count > 3 ? 17 : 20) * unit))
            .foregroundStyle(ink)
    }

    /// "IV" for 4. There are nine cells today.
    static func roman(_ number: Int) -> String {
        var left = number
        var text = ""
        for (value, sign) in [(10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")] {
            while left >= value {
                text += sign
                left -= value
            }
        }
        return text
    }
}

/// The wooden leaf: five planks, two iron straps with their studs, a barred window, the number.
private struct DoorLeaf: View {
    let numeral: Text
    let isOpen: Bool
    let isToday: Bool
    let unit: CGFloat

    var body: some View {
        Canvas { context, _ in draw(in: context) }
            .overlay {
                numeral
                    .position(x: 33 * unit, y: 64 * unit)
                    .opacity(isOpen ? 0 : 1)
            }
            // Ajar, it is turned from the light, and its edge catches a little of it.
            .overlay { Color.black.opacity(isOpen ? 0.42 : 0) }
            .overlay(alignment: .trailing) {
                Color(hex: 0x8B6735)
                    .frame(width: 3 * unit)
                    .opacity(isOpen ? 1 : 0)
            }
    }

    private func draw(in context: GraphicsContext) {
        func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
            CGRect(x: x * unit, y: y * unit, width: width * unit, height: height * unit)
        }
        let wood: [Color] = isToday ? [Color(hex: 0x4A3420), Color(hex: 0x231710)] : [Color(hex: 0x2F2822), Color(hex: 0x171310)]
        context.fill(Path(box(0, 0, 66, 98)),
                     with: .linearGradient(Gradient(colors: wood), startPoint: .zero, endPoint: CGPoint(x: 0, y: 98 * unit)))
        let seams: [CGFloat] = [13.2, 26.4, 39.6, 52.8]
        for x in seams {
            context.fill(Path(box(x - 0.5, 0, 1, 98)), with: .color(.black.opacity(0.45)))
            context.fill(Path(box(x + 0.6, 0, 0.8, 98)), with: .color(.white.opacity(0.05)))
        }
        let straps: [CGFloat] = [41, 84]
        let studs: [CGFloat] = [5, 19.8, 33, 46.2, 61]
        for y in straps {
            context.fill(Path(box(0, y - 2.5, 66, 5)), with: .color(Color(hex: isToday ? 0x1A110A : 0x0C0A09)))
            for x in studs {
                context.fill(Path(ellipseIn: box(x - 1.3, y - 1.3, 2.6, 2.6)), with: .color(Color(hex: isToday ? 0xB98D4C : 0x7D746A)))
            }
        }
        let window = Path(roundedRect: box(20, 15, 26, 17), cornerRadius: 3 * unit)
        context.fill(window, with: .color(Color(hex: isToday ? 0xF0B65A : 0x0A0908)))
        let bars: [CGFloat] = [26.5, 33, 39.5]
        for x in bars {
            context.fill(Path(box(x - 1, 15, 2, 17)), with: .color(Color(hex: isToday ? 0x2A1B0E : 0x4A443E)))
        }
        context.stroke(window, with: .color(.black.opacity(0.5)), lineWidth: unit)
    }
}

/// A round arch standing on the ground, this many hundredths in from each side.
private struct DoorArch: Shape {
    let inset: CGFloat

    func path(in rect: CGRect) -> Path {
        let unit: CGFloat = rect.width / 100
        let foot: CGFloat = rect.minY + 112 * unit
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + inset * unit, y: foot))
        path.addArc(center: CGPoint(x: rect.midX, y: rect.minY + 49 * unit), radius: (50 - inset) * unit,
                    startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        path.addLine(to: CGPoint(x: rect.maxX - inset * unit, y: foot))
        path.closeSubpath()
        return path
    }
}

/// The lines between the arch's stones: seven around the top, three up each side.
private struct DoorJoints: Shape {
    func path(in rect: CGRect) -> Path {
        let unit: CGFloat = rect.width / 100
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * unit, y: rect.minY + y * unit) }
        var path = Path()
        for stone in 0...7 {
            let angle: CGFloat = .pi * (1 - CGFloat(stone) / 7)
            path.move(to: point(50 + 33 * cos(angle), 49 - 33 * sin(angle)))
            path.addLine(to: point(50 + 40 * cos(angle), 49 - 40 * sin(angle)))
        }
        let courses: [CGFloat] = [70, 91]
        for y in courses {
            path.move(to: point(10, y))
            path.addLine(to: point(17, y))
            path.move(to: point(83, y))
            path.addLine(to: point(90, y))
        }
        return path
    }
}
