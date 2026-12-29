import Foundation

// From what the scene shows at one moment (`PuppetScene.frame(at:)`) to what the phone's graphics
// chip draws: corners with their place in the painting and in a picture, and one drawing per item.
// Nothing here knows Metal, so it can be checked anywhere.
//
// The workshop's films were drawn by its Python drawer (puppet/render.py), and this is the same
// drawing: every picture is laid "over" what is behind it, back to front; a mesh is a picture on a
// bent grid; a sprite is a picture scaled and turned about its anchor; a film is a mesh whose picture
// is another one from moment to moment.
//
// The workshop counts a pixel by its middle: the picture's pixel (0, 0) is the point (0, 0). The
// graphics chip counts from a pixel's corner, half a pixel earlier. So every place in the painting
// and every place in a picture gets half a pixel added (`half`), and the two drawings agree.

/// One picture of a kit, as the drawer needs it, or one of its little films.
struct PuppetArt: Equatable {
    /// How a film runs: its pictures a second, and how many it has.
    struct Film: Equatable {
        let fps: Double
        let pictures: Int

        /// Which picture is up when it has run for so many seconds. The last one stays.
        func picture(after seconds: Double) -> Int {
            max(0, min(pictures - 1, Int(seconds * fps + 1e-6)))
        }
    }

    /// Which of the kit's textures it is. Of a film: which of the kit's films.
    var texture: Int
    /// Its size, in its own pixels.
    var width: Double
    var height: Double
    /// A sprite's anchor, in its own pixels: the point that is put at the item's (x, y).
    var anchorX = 0.0
    var anchorY = 0.0
    /// A mesh's grid: its cell in the picture's pixels, and its cells across and down.
    var cell = 0.0
    var cols = 0
    var rows = 0
    /// Where the triangles of a mesh's painted cells are in the kit's list of corners' numbers.
    var indexStart = 0
    var indexCount = 0
    /// The corner of the painting a mesh's picture was cut from, in the painting's pixels.
    var left = 0.0
    var top = 0.0
    /// How it hides the weather behind it.
    var hides = PuppetCover.nothing
    /// Nil for a picture that stands still.
    var film: Film?
}

/// One drawing: a picture, and the triangles that show it.
struct PuppetDraw: Equatable {
    var texture: Int
    /// Which picture of a film: `texture` is the film's number then. Nil for a picture that stands still.
    var picture: Int?
    /// The triangles' corners in the kit's list of numbers: where they start and how many.
    var indexStart: Int
    var indexCount: Int
    /// The item's first corner among all the corners of this moment.
    var baseVertex: Int
    /// Its triangles are in this moment's own list (`PuppetMoment.folded`) instead of the kit's.
    var isFolded = false
    /// Only in the players' shape (`PuppetDrawList.buildShape`): the part of the painting this
    /// picture was cut from (x, y, width, height, the whole painting being 1 by 1), where the
    /// still's own mask says what of it is in front. Nil when all of the picture is.
    var cut: SIMD4<Float>?
}

/// All there is to draw at one moment. It is used again and again, so that drawing sixty times a
/// second asks for no new memory.
struct PuppetMoment {
    /// Every corner, five numbers each (`PuppetDrawList.floatsPerVertex`).
    var vertices: [Float] = []
    /// One drawing for each item, back to front.
    var draws: [PuppetDraw] = []
    /// The triangles of whatever is folded over at this moment, as the numbers of their corners.
    var folded: [UInt16] = []

    fileprivate mutating func clear() {
        vertices.removeAll(keepingCapacity: true)
        draws.removeAll(keepingCapacity: true)
        folded.removeAll(keepingCapacity: true)
    }
}

enum PuppetDrawList {
    /// A corner is five numbers: where it is in the painting (x, y, in the painting's pixels from
    /// its top left corner), where it is in its picture (u, v, 0 to 1), and how solid (0 to 1).
    static let floatsPerVertex = 5
    /// The two triangles of a four-cornered picture: the kit's list of numbers begins with them.
    static let quad: [UInt16] = [0, 1, 2, 0, 2, 3]
    /// From the middle of a pixel to its corner.
    static let half = 0.5

    /// Which cells of a mesh's grid hold any paint, row by row. A cell also counts when paint lies
    /// within a pixel of it, because a picture's edge is drawn softly into its neighbours.
    /// - Parameter pixels: the picture, four bytes a pixel, the fourth how solid it is.
    static func paintedCells(rgba pixels: [UInt8], width: Int, height: Int, cell: Double, cols: Int, rows: Int) -> [Bool] {
        var painted = [Bool](repeating: false, count: max(0, cols * rows))
        guard cell > 0, cols > 0, rows > 0, width > 0, height > 0, pixels.count >= width * height * 4 else { return painted }
        pixels.withUnsafeBufferPointer { bytes in
            for row in 0..<rows {
                let top = max(0, Int((Double(row) * cell).rounded(.down)) - 1)
                let bottom = min(height, Int((Double(row + 1) * cell).rounded(.up)) + 1)
                for col in 0..<cols {
                    let left = max(0, Int((Double(col) * cell).rounded(.down)) - 1)
                    let right = min(width, Int((Double(col + 1) * cell).rounded(.up)) + 1)
                    guard left < right, top < bottom else { continue }
                    var found = false
                    var y = top
                    while y < bottom, !found {
                        var at = (y * width + left) * 4 + 3
                        for _ in left..<right {
                            if bytes[at] != 0 { found = true; break }
                            at += 4
                        }
                        y += 1
                    }
                    painted[row * cols + col] = found
                }
            }
        }
        return painted
    }

    /// The triangles of a mesh's painted cells, as the numbers of its corners (counted row by row,
    /// `cols + 1` to a row). Two to a cell, as the workshop cuts them: (r, c) (r, c+1) (r+1, c+1)
    /// and (r, c) (r+1, c+1) (r+1, c).
    static func indices(cols: Int, rows: Int, painted: [Bool]) -> [UInt16] {
        var out: [UInt16] = []
        guard cols > 0, rows > 0, painted.count == cols * rows, (cols + 1) * (rows + 1) <= Int(UInt16.max) + 1 else { return out }
        out.reserveCapacity(painted.count * 6)
        for row in 0..<rows {
            for col in 0..<cols where painted[row * cols + col] {
                let a = UInt16(row * (cols + 1) + col), b = a + 1
                let d = UInt16((row + 1) * (cols + 1) + col), e = d + 1
                out.append(contentsOf: [a, b, e, a, e, d])
            }
        }
        return out
    }

    /// The triangles that are drawn of a grid that is folded over. A sleeve that is bent sharply folds
    /// inside the elbow, and a glove inside the wrist: the part that shows its back there is left out.
    /// What a fold only presses thin is drawn like the rest. Without it the wall behind the player
    /// would show through his elbow as a line of bright dots.
    /// - Parameters:
    ///   - triangles: the numbers of their corners, three to a triangle.
    ///   - corners: where the grid's corners are now, x and y.
    /// - Returns: nil when nothing of it is folded: then all of them are drawn.
    static func unfolded(_ triangles: ArraySlice<UInt16>, corners: [Double]) -> [UInt16]? {
        triangles.withUnsafeBufferPointer { list in
            corners.withUnsafeBufferPointer { at in
                // Twice what a triangle covers now: less than nothing when it shows its back.
                func covers(_ first: Int) -> Double {
                    let a = 2 * Int(list[first]), b = 2 * Int(list[first + 1]), c = 2 * Int(list[first + 2])
                    return (at[b] - at[a]) * (at[c + 1] - at[a + 1]) - (at[b + 1] - at[a + 1]) * (at[c] - at[a])
                }
                let every = stride(from: 0, to: list.count - 2, by: 3)
                guard every.contains(where: { covers($0) < 0 }) else { return nil }
                var kept: [UInt16] = []
                kept.reserveCapacity(list.count)
                for first in every where covers(first) > 1e-3 { kept.append(contentsOf: list[first..<first + 3]) }
                return kept
            }
        }
    }

    /// Everything to draw for one moment, back to front: the clean plate first, then the scene's
    /// items. An item whose picture the kit lacks, or whose grid is not the kit's, is left out.
    /// - Parameters:
    ///   - numbers: the kit's list of corners' numbers (`PuppetKit.numbers`).
    ///   - plate: the plate's texture, when there is one.
    ///   - moment: filled with it. What it held is gone.
    static func build(_ items: [PuppetItem], art: [String: PuppetArt], numbers: [UInt16], plate: Int?,
                      sceneWidth: Double = 1920, sceneHeight: Double = 1080, into moment: inout PuppetMoment) {
        moment.clear()
        if let plate { moment.draws.append(whole(plate, sceneWidth, sceneHeight, &moment.vertices)) }
        for item in items {
            guard let picture = art[item.name], let draw = drawing(of: item, as: picture, numbers, &moment) else { continue }
            moment.draws.append(draw)
        }
    }

    /// What of one moment hides the weather behind it, back to front: what never moves first, then
    /// both players, their hands, their animals and the pieces on the table (`PuppetCover`). For the
    /// small picture that the weather keeps behind (`PuppetShape`).
    /// - Parameter still: the texture of what never moves.
    static func buildShape(_ items: [PuppetItem], art: [String: PuppetArt], numbers: [UInt16], still: Int,
                           sceneWidth: Double = 1920, sceneHeight: Double = 1080, into moment: inout PuppetMoment) {
        moment.clear()
        moment.draws.append(whole(still, sceneWidth, sceneHeight, &moment.vertices))
        for item in items {
            guard let picture = art[item.name], picture.hides != .nothing,
                  var draw = drawing(of: item, as: picture, numbers, &moment) else { continue }
            if picture.hides == .painted {
                draw.cut = SIMD4(Float(picture.left / sceneWidth), Float(picture.top / sceneHeight),
                                 Float(picture.width / sceneWidth), Float(picture.height / sceneHeight))
            }
            moment.draws.append(draw)
        }
    }

    /// A corner's five numbers.
    private static func corner(_ x: Double, _ y: Double, _ u: Double, _ v: Double, _ alpha: Float, _ vertices: inout [Float]) {
        vertices.append(Float(x))
        vertices.append(Float(y))
        vertices.append(Float(u))
        vertices.append(Float(v))
        vertices.append(alpha)
    }

    /// A picture that fills the whole painting.
    private static func whole(_ texture: Int, _ width: Double, _ height: Double, _ vertices: inout [Float]) -> PuppetDraw {
        let base = vertices.count / floatsPerVertex
        corner(0, 0, 0, 0, 1, &vertices)
        corner(width, 0, 1, 0, 1, &vertices)
        corner(width, height, 1, 1, 1, &vertices)
        corner(0, height, 0, 1, 1, &vertices)
        return PuppetDraw(texture: texture, indexStart: 0, indexCount: quad.count, baseVertex: base)
    }

    /// One item: its corners, and how it is drawn. Nil, and no corners, when there is nothing of it
    /// to see or its grid is not the kit's.
    private static func drawing(of item: PuppetItem, as picture: PuppetArt, _ numbers: [UInt16], _ moment: inout PuppetMoment) -> PuppetDraw? {
        guard picture.width > 0, picture.height > 0 else { return nil }
        let base = moment.vertices.count / floatsPerVertex
        switch item {
        case let .mesh(_, cols, rows, corners, alpha):
            let start = picture.indexStart, count = picture.indexCount
            guard alpha > 0, count > 0, start >= 0, start + count <= numbers.count, picture.cols == cols, picture.rows == rows,
                  corners.count == (cols + 1) * (rows + 1) * 2 else { return nil }
            let folded = unfolded(numbers[start..<start + count], corners: corners)
            if let folded, folded.isEmpty { return nil }
            let solid = Float(min(1, alpha))
            var at = 0
            for row in 0...rows {
                let v = (Double(row) * picture.cell + half) / picture.height
                for col in 0...cols {
                    corner(corners[at] + half, corners[at + 1] + half, (Double(col) * picture.cell + half) / picture.width, v, solid, &moment.vertices)
                    at += 2
                }
            }
            guard let folded else { return PuppetDraw(texture: picture.texture, indexStart: start, indexCount: count, baseVertex: base) }
            let first = moment.folded.count
            moment.folded.append(contentsOf: folded)
            return PuppetDraw(texture: picture.texture, indexStart: first, indexCount: folded.count, baseVertex: base, isFolded: true)

        case let .sprite(_, x, y, scale, alpha, turn):
            guard alpha > 0, scale > 0 else { return nil }
            let solid = Float(min(1, alpha))
            let c = cos(turn) * scale, s = sin(turn) * scale
            // The picture's own corners, counted from the middles of its pixels, from its anchor.
            let left = -half - picture.anchorX, right = picture.width - half - picture.anchorX
            let top = -half - picture.anchorY, bottom = picture.height - half - picture.anchorY
            // Turned clockwise on the screen (y runs down), then put at (x, y).
            corner(x + c * left - s * top + half, y + s * left + c * top + half, 0, 0, solid, &moment.vertices)
            corner(x + c * right - s * top + half, y + s * right + c * top + half, 1, 0, solid, &moment.vertices)
            corner(x + c * right - s * bottom + half, y + s * right + c * bottom + half, 1, 1, solid, &moment.vertices)
            corner(x + c * left - s * bottom + half, y + s * left + c * bottom + half, 0, 1, solid, &moment.vertices)
            return PuppetDraw(texture: picture.texture, indexStart: 0, indexCount: quad.count, baseVertex: base)

        case let .film(_, cols, rows, corners, alpha, seconds):
            let start = picture.indexStart, count = picture.indexCount
            guard let film = picture.film, alpha > 0, count > 0, start >= 0, start + count <= numbers.count,
                  cols > 0, rows > 0, picture.cols == cols, picture.rows == rows,
                  corners.count == (cols + 1) * (rows + 1) * 2 else { return nil }
            let solid = Float(min(1, alpha))
            // Its grid goes from edge to edge of it, however many cells that has.
            let across = picture.width / Double(cols), down = picture.height / Double(rows)
            var at = 0
            for row in 0...rows {
                let v = (Double(row) * down + half) / picture.height
                for col in 0...cols {
                    corner(corners[at] + half, corners[at + 1] + half, (Double(col) * across + half) / picture.width, v, solid, &moment.vertices)
                    at += 2
                }
            }
            return PuppetDraw(texture: picture.texture, picture: film.picture(after: seconds), indexStart: start, indexCount: count, baseVertex: base)
        }
    }

    /// Where the painting lies in what the phone shows, as the four numbers the drawing needs:
    /// a point (x, y) of the painting, in its pixels, is drawn at (x * scaleX + offsetX,
    /// y * scaleY + offsetY), where the view runs from -1 to 1 across and from 1 down to -1.
    /// - Parameters:
    ///   - frame: the painting's frame in the view, in the view's points (x, y, width, height).
    ///   - view: the view's size in points.
    static func placement(frame: (x: Double, y: Double, width: Double, height: Double), view: (width: Double, height: Double),
                          sceneWidth: Double = 1920, sceneHeight: Double = 1080)
        -> (scaleX: Float, scaleY: Float, offsetX: Float, offsetY: Float) {
        guard view.width > 0, view.height > 0, sceneWidth > 0, sceneHeight > 0 else { return (0, 0, 0, 0) }
        let scaleX = 2 * frame.width / (sceneWidth * view.width)
        let scaleY = -2 * frame.height / (sceneHeight * view.height)
        let offsetX = 2 * frame.x / view.width - 1
        let offsetY = 1 - 2 * frame.y / view.height
        return (Float(scaleX), Float(scaleY), Float(offsetX), Float(offsetY))
    }
}
