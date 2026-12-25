import Foundation

// From what the scene shows at one moment (`PuppetScene.frame(at:)`) to what the phone's graphics
// chip draws: corners with their place in the painting and in a picture, and one drawing per item.
// Nothing here knows Metal, so it can be checked anywhere.
//
// The workshop's films were drawn by its Python drawer (puppet/render.py), and this is the same
// drawing: every picture is laid "over" what is behind it, back to front; a mesh is a picture on a
// bent grid; a sprite is a picture scaled and turned about its anchor.
//
// The workshop counts a pixel by its middle: the picture's pixel (0, 0) is the point (0, 0). The
// graphics chip counts from a pixel's corner, half a pixel earlier. So every place in the painting
// and every place in a picture gets half a pixel added (`half`), and the two drawings agree.

/// One picture of a kit, as the drawer needs it.
struct PuppetArt: Equatable {
    /// Which of the kit's textures it is.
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
}

/// One drawing: a picture, and the triangles that show it.
struct PuppetDraw: Equatable {
    var texture: Int
    /// The triangles' corners in the kit's list of numbers: where they start and how many.
    var indexStart: Int
    var indexCount: Int
    /// The item's first corner among all the corners of this moment.
    var baseVertex: Int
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

    /// Everything to draw for one moment, back to front: the clean plate first, then the scene's
    /// items. An item whose picture the kit lacks, or whose grid is not the kit's, is left out.
    /// - Parameters:
    ///   - plate: the plate's texture, when there is one.
    ///   - vertices: filled with the corners, five numbers each. Emptied first; its room is kept,
    ///     so drawing sixty times a second asks for no new memory.
    ///   - draws: filled with one drawing per item. Emptied first.
    static func build(_ items: [PuppetItem], art: [String: PuppetArt], plate: Int?,
                      sceneWidth: Double = 1920, sceneHeight: Double = 1080,
                      vertices: inout [Float], draws: inout [PuppetDraw]) {
        vertices.removeAll(keepingCapacity: true)
        draws.removeAll(keepingCapacity: true)

        func corner(_ x: Double, _ y: Double, _ u: Double, _ v: Double, _ alpha: Float) {
            vertices.append(Float(x))
            vertices.append(Float(y))
            vertices.append(Float(u))
            vertices.append(Float(v))
            vertices.append(alpha)
        }

        if let plate {
            corner(0, 0, 0, 0, 1)
            corner(sceneWidth, 0, 1, 0, 1)
            corner(sceneWidth, sceneHeight, 1, 1, 1)
            corner(0, sceneHeight, 0, 1, 1)
            draws.append(PuppetDraw(texture: plate, indexStart: 0, indexCount: quad.count, baseVertex: 0))
        }

        for item in items {
            switch item {
            case let .mesh(name, cols, rows, corners, alpha):
                guard alpha > 0, let picture = art[name], picture.indexCount > 0, picture.width > 0, picture.height > 0,
                      picture.cols == cols, picture.rows == rows, corners.count == (cols + 1) * (rows + 1) * 2 else { continue }
                let base = vertices.count / floatsPerVertex
                let solid = Float(min(1, alpha))
                var at = 0
                for row in 0...rows {
                    let v = (Double(row) * picture.cell + half) / picture.height
                    for col in 0...cols {
                        corner(corners[at] + half, corners[at + 1] + half, (Double(col) * picture.cell + half) / picture.width, v, solid)
                        at += 2
                    }
                }
                draws.append(PuppetDraw(texture: picture.texture, indexStart: picture.indexStart, indexCount: picture.indexCount, baseVertex: base))

            case let .sprite(name, x, y, scale, alpha, turn):
                guard alpha > 0, scale > 0, let picture = art[name], picture.width > 0, picture.height > 0 else { continue }
                let base = vertices.count / floatsPerVertex
                let solid = Float(min(1, alpha))
                let c = cos(turn) * scale, s = sin(turn) * scale
                // The picture's own corners, counted from the middles of its pixels, from its anchor.
                let left = -half - picture.anchorX, right = picture.width - half - picture.anchorX
                let top = -half - picture.anchorY, bottom = picture.height - half - picture.anchorY
                // Turned clockwise on the screen (y runs down), then put at (x, y).
                corner(x + c * left - s * top + half, y + s * left + c * top + half, 0, 0, solid)
                corner(x + c * right - s * top + half, y + s * right + c * top + half, 1, 0, solid)
                corner(x + c * right - s * bottom + half, y + s * right + c * bottom + half, 1, 1, solid)
                corner(x + c * left - s * bottom + half, y + s * left + c * bottom + half, 0, 1, solid)
                draws.append(PuppetDraw(texture: picture.texture, indexStart: 0, indexCount: quad.count, baseVertex: base))
            }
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
