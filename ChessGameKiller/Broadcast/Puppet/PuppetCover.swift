import Foundation

/// How a picture of a living painting hides the weather behind it.
///
/// The weather lies over the whole painting, and stays behind whoever sits in front of it by a
/// small picture of where they are. The players lean and reach as the game goes, so that picture is
/// made anew for each moment, from the very items the painting is drawn from (`PuppetShape`). This
/// says what of them counts.
///
/// Nothing here knows Metal, so it can be checked anywhere.
enum PuppetCover {
    /// Nothing of its own: shut eyes, the mouth of a sleeve, the painting's own strip over an arm all lie
    /// on something that hides it already; a shadow, or a fire's light on a wall, hides nothing.
    case nothing
    /// What the still has in front there: an animal. Its picture has some of the wood or the sky
    /// round it, so the still's own mask says which part of it counts, and that part goes wherever
    /// the picture goes.
    case painted
    /// All of its picture: a player, whose pictures are cut out along his edge. When he leans in, more
    /// of him shows than the still knows of, and of an arm that is out it knows nothing.
    case whole
    /// A piece on the little table: all of its picture too. The rain's rings, and light on the water, stay behind it.
    case piece

    /// - Parameters:
    ///   - item: a picture's name, as the scene calls it (`PuppetItem`).
    ///   - hall: whose painting it is.
    init(_ item: String, in hall: BroadcastHall) {
        if item == "shadow" || item.hasPrefix("light-") || item.hasSuffix("-lids") {
            self = .nothing
        } else if item.hasPrefix("mover-") {
            // The Hunter's horse is cut out like its rider: it tosses its head clear of all the still has of it.
            self = hall == .hunter && item == "mover-horse" ? .whole : .painted
        } else if let side = PuppetSide.allCases.first(where: { item.hasPrefix($0.rawValue + "-") }) {
            switch item.dropFirst(side.rawValue.count + 1) {
            case "patch", "cuff": self = .nothing
            default: self = .whole
            }
        } else {
            self = .piece
        }
    }

    // MARK: The still's own mask, taken apart

    /// Lays a picture where it was cut from into a small picture of the whole painting: how much of
    /// each place it covers.
    /// - Parameters:
    ///   - pixels: the picture, four bytes a pixel, the fourth how solid it is.
    ///   - left, top: its corner in the painting, in the painting's pixels.
    ///   - map: `width` by `height`, a pixel of it being `each` by `each` of the painting's.
    static func lay(rgba pixels: [UInt8], width: Int, height: Int, left: Int, top: Int,
                    into map: inout [UInt8], mapWidth: Int, mapHeight: Int, each: Int = 6) {
        guard width > 0, height > 0, each > 0, pixels.count >= width * height * 4, map.count == mapWidth * mapHeight else { return }
        guard left + width > 0, top + height > 0, left < mapWidth * each, top < mapHeight * each else { return }
        let cols = max(0, left) / each ..< min(mapWidth, (left + width + each - 1) / each)
        let rows = max(0, top) / each ..< min(mapHeight, (top + height + each - 1) / each)
        var sums = [Int](repeating: 0, count: cols.count)
        pixels.withUnsafeBufferPointer { bytes in
            for row in rows {
                for i in sums.indices { sums[i] = 0 }
                for y in max(top, row * each) ..< min(top + height, (row + 1) * each) {
                    let line = ((y - top) * width - left) * 4 + 3
                    for (i, col) in cols.enumerated() {
                        for x in max(left, col * each) ..< min(left + width, (col + 1) * each) { sums[i] += Int(bytes[line + x * 4]) }
                    }
                }
                for (i, col) in cols.enumerated() {
                    // Laid over what is there already.
                    let own = sums[i] / (each * each), at = row * mapWidth + col
                    let under = Int(map[at]) * (255 - own) / 255
                    map[at] = UInt8(min(255, own + under))
                }
            }
        }
    }

    /// What of the still's mask never moves: a chair, the legs under the table. That is what is left
    /// of it where no picture that moves covers it. A thin rim is left all round a body too, where
    /// the two were cut a little differently: it is dropped, or it would stand there like a ghost
    /// when he leans away.
    /// - Parameters:
    ///   - rest: the still's mask.
    ///   - covered: how much of each place the pictures that move cover while everybody is at rest.
    static func still(rest: [UInt8], covered: [UInt8], width: Int, height: Int) -> [UInt8] {
        guard rest.count == width * height, covered.count == rest.count, width > 0, height > 0 else { return rest }
        let own = covered.map { UInt8(min(255, 2 * Int($0))) }
        let left = zip(rest, own).map { there, gone -> UInt8 in
            let stays = Int(there) * (255 - Int(gone))
            return UInt8(stays / 255)
        }
        let near = spread(own, by: 3, width: width, height: height)
        // What is wider than two pixels comes back whole.
        let thick = spread(shrink(left, by: 1, width: width, height: height), by: 2, width: width, height: height)
        return left.indices.map { near[$0] >= 128 ? min(left[$0], thick[$0]) : left[$0] }
    }

    /// Adds a box with soft edges.
    /// - Parameters:
    ///   - box: x, y, width, height, in the map's pixels.
    ///   - soft: how far outside the box it fades to nothing.
    static func add(box: (x: Double, y: Double, width: Double, height: Double), soft: Double, to map: inout [UInt8], width: Int, height: Int) {
        guard map.count == width * height, box.width > 0, box.height > 0, soft > 0 else { return }
        for y in 0..<height {
            let down = max(box.y - Double(y) - 0.5, Double(y) + 0.5 - box.y - box.height, 0)
            guard down < soft else { continue }
            for x in 0..<width {
                let across = max(box.x - Double(x) - 0.5, Double(x) + 0.5 - box.x - box.width, 0)
                let far = (across * across + down * down).squareRoot() / soft
                guard far < 1 else { continue }
                map[y * width + x] = max(map[y * width + x], UInt8(255 * (1 - far)))
            }
        }
    }

    /// Each pixel becomes the most (`spread`) or the least (`shrink`) of those within `by` of it.
    private static func spread(_ map: [UInt8], by reach: Int, width: Int, height: Int) -> [UInt8] {
        sweep(map, by: reach, width: width, height: height) { max($0, $1) }
    }

    private static func shrink(_ map: [UInt8], by reach: Int, width: Int, height: Int) -> [UInt8] {
        sweep(map, by: reach, width: width, height: height) { min($0, $1) }
    }

    /// First along the rows, then down the columns.
    private static func sweep(_ map: [UInt8], by reach: Int, width: Int, height: Int, _ pick: (UInt8, UInt8) -> UInt8) -> [UInt8] {
        var across = map, out = map
        for y in 0..<height {
            for x in 0..<width {
                var best = map[y * width + x]
                for near in max(0, x - reach)...min(width - 1, x + reach) { best = pick(best, map[y * width + near]) }
                across[y * width + x] = best
            }
        }
        for y in 0..<height {
            for x in 0..<width {
                var best = across[y * width + x]
                for near in max(0, y - reach)...min(height - 1, y + reach) { best = pick(best, across[near * width + x]) }
                out[y * width + x] = best
            }
        }
        return out
    }
}
