import Foundation

/// The masks a scene's weather needs, small pictures in gray: which part of the painting is the
/// weather's own to draw, where the two players sit, and everywhere they come while the game goes on.
/// They are packed, one file for each scene (`weather-<scene>.shapes`, scripts/broadcast/weather/pack.py).
///
/// The file: the length of its table of contents (four bytes, the lowest first), the table (JSON),
/// then the masks one after the other, one byte to a pixel, deflated.
final class BroadcastShapes {
    static let width = 320
    static let height = 180
    /// A little outside a player's edge, which is at half: a shape is a soft ramp.
    static let edge: UInt8 = 96

    private struct Mask: Decodable {
        let name: String
        let width: Int
        let height: Int
        /// Where it begins, after the table, and how long it is.
        let at: Int
        let bytes: [Int]
    }

    private struct Contents: Decodable {
        let masks: [Mask]
    }

    private let data: Data
    private let body: Int
    private let masks: [Mask]
    /// Both players at rest, as in the still.
    let rest: [UInt8]
    /// Everywhere a player comes while the game goes on: where the two sit at rest, and wherever one of
    /// them, his hand or his animal goes. Where they are at one moment, the painting itself says
    /// (`PuppetShape`). A file packed without it has them at rest.
    let reach: [UInt8]

    init?(_ data: Data) {
        guard data.count > 4 else { return nil }
        let length = data.prefix(4).reversed().reduce(0) { $0 << 8 | Int($1) }
        guard data.count >= 4 + length,
              let contents = try? JSONDecoder().decode(Contents.self, from: data.dropFirst(4).prefix(length)) else { return nil }
        self.data = data
        body = 4 + length
        masks = contents.masks
        guard let rest = Self.players("rest", in: data, from: body, among: masks) else { return nil }
        self.rest = rest
        reach = Self.players("reach", in: data, from: body, among: masks) ?? rest
    }

    convenience init?(hall: BroadcastHall, in bundle: Bundle = .main) {
        guard let url = bundle.url(forResource: "weather-\(hall.rawValue)", withExtension: "shapes"),
              let data = try? Data(contentsOf: url) else { return nil }
        self.init(data)
    }

    /// A mask of the scene, one byte to a pixel.
    func mask(_ name: String) -> (width: Int, height: Int, pixels: [UInt8])? {
        guard let mask = masks.first(where: { $0.name == name }), let pixels = Self.unpack(mask, in: data, from: body) else { return nil }
        return (mask.width, mask.height, pixels)
    }

    /// One of the two masks of the players, `width` by `height`.
    private static func players(_ name: String, in data: Data, from body: Int, among masks: [Mask]) -> [UInt8]? {
        guard let mask = masks.first(where: { $0.name == name }), mask.width == width, mask.height == height else { return nil }
        return unpack(mask, in: data, from: body)
    }

    private static func unpack(_ mask: Mask, in data: Data, from body: Int) -> [UInt8]? {
        guard mask.width > 0, mask.height > 0, mask.at >= 0, let bytes = mask.bytes.first, bytes > 0,
              body + mask.at + bytes <= data.count else { return nil }
        let packed = data.subdata(in: data.startIndex + body + mask.at ..< data.startIndex + body + mask.at + bytes)
        guard let plain = try? (packed as NSData).decompressed(using: .zlib) as Data, plain.count == mask.width * mask.height else { return nil }
        return [UInt8](plain)
    }

    /// Whether a player is behind a part of the screen, or comes there at any time while the game
    /// goes on (`reach`): what lands on the glass (`BroadcastGlass`) keeps off all of that.
    /// - Parameters:
    ///   - box: the part, in the screen's points.
    ///   - scene: where the whole scene lies on that screen (`BroadcastLayout.sceneFrame`).
    func comesBehind(_ box: CGRect, scene: CGRect) -> Bool {
        guard scene.width > 1, scene.height > 1, !box.isEmpty else { return false }
        let wide = CGFloat(Self.width) / scene.width, high = CGFloat(Self.height) / scene.height
        let left = max(0, Int(((box.minX - scene.minX) * wide).rounded(.down)))
        let right = min(Self.width - 1, Int(((box.maxX - scene.minX) * wide).rounded(.down)))
        let top = max(0, Int(((box.minY - scene.minY) * high).rounded(.down)))
        let bottom = min(Self.height - 1, Int(((box.maxY - scene.minY) * high).rounded(.down)))
        // Off the scene there is nobody.
        guard left <= right, top <= bottom else { return false }
        for y in top...bottom {
            for x in left...right where reach[y * Self.width + x] >= Self.edge { return true }
        }
        return false
    }
}
