import ChessKit
import SceneKit
import UIKit
import XCTest
@testable import ChessGameKiller

/// Draws the Android app's tilted board from this app's own 3D board, so the two look the same:
/// the empty gilded board from each side, every piece of every set standing on it (with the
/// shadow it throws), and where each square lies on the picture. Runs only when ANDROID_ART_DIR
/// is set (the "Android board art" workflow); otherwise it does nothing.
@MainActor
final class AndroidBoardArtTests: XCTestCase {
    private static let side: CGFloat = 390
    private static let scale: CGFloat = 3
    /// Where each piece is drawn: near the middle, so one picture serves every square.
    private static let home = Square.e4

    func testDrawTheAndroidBoard() throws {
        guard let dir = ProcessInfo.processInfo.environment["ANDROID_ART_DIR"] else { return }
        let out = URL(fileURLWithPath: dir)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        var sets: [String: Any] = [:]
        var sides: [String: Any] = [:]
        var nextID = 1
        // The six sets on the gilded board, and Home's clay pieces (its board of the day).
        let looks: [(String, SculptedLook)] = PieceSet.allCases.map { ($0.rawValue, $0.dress(.gilded)) } + [("clay", .clay)]
        for (setName, look) in looks {
            var pieces: [String: Any] = [:]
            for flipped in [false, true] {
                let (scene, window) = try stage(look: look)
                let size = scene.view.bounds.size
                let side = flipped ? "black" : "white"
                // The empty board, with its files and ranks.
                scene.apply(SculptedBoardState(pieces: [], flipped: flipped, showsCoordinates: true), animated: false)
                settle()
                let board = try XCTUnwrap(scene.still(from: scene.camera, size: size, scale: Self.scale))
                if setName == PieceSet.stone.rawValue {
                    try png(board, out.appendingPathComponent("board_\(side).png"))
                    sides[side] = layout(scene.camera, size: size)
                }
                scene.apply(SculptedBoardState(pieces: [], flipped: flipped, showsCoordinates: false), animated: false)
                settle()
                let bare = try XCTUnwrap(scene.still(from: scene.camera, size: size, scale: Self.scale))
                let foot = scene.camera.screenPoint(SculptedCamera.position(of: Self.home), in: size)
                for color in [Piece.Color.white, .black] {
                    for kind in [Piece.Kind.king, .queen, .rook, .bishop, .knight, .pawn] {
                        let piece = Piece(kind, color: color, square: Self.home)
                        // A new piece each time, on a cleared board, so the scene makes it afresh.
                        scene.apply(SculptedBoardState(pieces: [], flipped: flipped, showsCoordinates: false), animated: false)
                        settle()
                        nextID += 1
                        let state = SculptedBoardState(pieces: [PlacedPiece(id: nextID, piece: piece)], flipped: flipped,
                                                       showsCoordinates: false)
                        scene.apply(state, animated: false)
                        settle()
                        let onBoard = try XCTUnwrap(scene.still(from: scene.camera, size: size, scale: Self.scale))
                        let hidden = hideAllButPieces(scene)
                        let alone = try XCTUnwrap(scene.still(from: scene.camera, size: size, scale: Self.scale))
                        hidden.forEach { $0.isHidden = false }
                        let name = "\(setName)_\(color == .white ? "w" : "b")\(letter(kind))_\(side)"
                        let (sprite, origin) = try XCTUnwrap(cutOut(piece: alone, onBoard: onBoard, bare: bare))
                        try png(sprite, out.appendingPathComponent("\(name.lowercased()).png"))
                        pieces[name.lowercased()] = [
                            "footX": Double(foot.x * Self.scale - origin.x),
                            "footY": Double(foot.y * Self.scale - origin.y),
                        ]
                    }
                }
                window.isHidden = true
            }
            sets[setName] = pieces
        }
        let info: [String: Any] = [
            "width": Double(Self.side * Self.scale),
            "height": Double((Self.side / SculptedBoardView.aspect).rounded() * Self.scale),
            "home": "e4",
            "sides": sides,
            "pieces": sets,
        ]
        let data = try JSONSerialization.data(withJSONObject: info, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: out.appendingPathComponent("board.json"))
    }

    // MARK: Helpers

    private func letter(_ kind: Piece.Kind) -> String {
        switch kind {
        case .king: return "K"
        case .queen: return "Q"
        case .rook: return "R"
        case .bishop: return "B"
        case .knight: return "N"
        case .pawn: return "P"
        }
    }

    /// Where every square's corners and middle fall on the picture (in pixels), and how much
    /// larger a piece stands on each square than on the home square.
    private func layout(_ camera: SculptedCamera, size: CGSize) -> [String: Any] {
        var corners: [[Double]] = []
        for rank in 0...8 {
            for file in 0...8 {
                let p = camera.screenPoint(SIMD3(Float(file) - 4, 0, 4 - Float(rank)), in: size)
                corners.append([Double(p.x * Self.scale), Double(p.y * Self.scale)])
            }
        }
        let homeDepth = depth(camera, SculptedCamera.position(of: Self.home))
        var squares: [[Double]] = []
        for rank in 0..<8 {
            for file in 0..<8 {
                let center = SIMD3(Float(file) - 3.5, 0, 3.5 - Float(rank))
                let p = camera.screenPoint(center, in: size)
                squares.append([Double(p.x * Self.scale), Double(p.y * Self.scale), Double(homeDepth / depth(camera, center))])
            }
        }
        return ["corners": corners, "squares": squares]
    }

    private func depth(_ camera: SculptedCamera, _ point: SIMD3<Float>) -> Float {
        simd_dot(point - camera.eye, simd_normalize(camera.target - camera.eye))
    }

    /// Hides everything at the top of the scene that holds no piece, light or camera.
    private func hideAllButPieces(_ scene: SculptedBoardScene) -> [SCNNode] {
        guard let root = scene.view.scene?.rootNode else { return [] }
        func keeps(_ node: SCNNode) -> Bool {
            if node.light != nil || node.camera != nil || (node.name ?? "").hasPrefix("piece-") { return true }
            return node.childNodes.contains(where: keeps)
        }
        let hidden = root.childNodes.filter { !$0.isHidden && !keeps($0) }
        hidden.forEach { $0.isHidden = true }
        return hidden
    }

    private func settle() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.25))
    }

    private func stage(look: SculptedLook) throws -> (SculptedBoardScene, UIWindow) {
        let scene = SculptedBoardScene(look: look, assets: SculptedAssets())
        let windowScene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: windowScene)
        window.frame = CGRect(x: 0, y: 0, width: Self.side, height: (Self.side / SculptedBoardView.aspect).rounded())
        let host = UIViewController()
        scene.view.frame = host.view.bounds
        scene.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.view.addSubview(scene.view)
        window.rootViewController = host
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(1.0))
        return (scene, window)
    }

    private struct Pixels {
        let width: Int
        let height: Int
        var data: [UInt8]

        init?(_ image: UIImage) {
            guard let cg = image.cgImage else { return nil }
            width = cg.width
            height = cg.height
            data = [UInt8](repeating: 0, count: width * height * 4)
            let space = CGColorSpaceCreateDeviceRGB()
            let drawn = data.withUnsafeMutableBytes { raw -> Bool in
                guard let context = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                              bytesPerRow: width * 4, space: space,
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
                context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
                return true
            }
            if !drawn { return nil }
        }

        func luma(_ i: Int) -> Double {
            0.3 * Double(data[i]) + 0.59 * Double(data[i + 1]) + 0.11 * Double(data[i + 2])
        }

        func image(cropping rect: CGRect) -> UIImage? {
            var copy = data
            let space = CGColorSpaceCreateDeviceRGB()
            let cg: CGImage? = copy.withUnsafeMutableBytes { raw in
                CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                          space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
            }
            return cg?.cropping(to: rect).map { UIImage(cgImage: $0) }
        }
    }

    /// The piece on its own, with the shadow it throws on the stone laid under it in black, cut
    /// down to what shows. Returns the picture and where its top left sat on the board's picture.
    private func cutOut(piece: UIImage, onBoard: UIImage, bare: UIImage) -> (UIImage, CGPoint)? {
        guard var alone = Pixels(piece), let lit = Pixels(onBoard), let empty = Pixels(bare),
              alone.width == lit.width, alone.width == empty.width else { return nil }
        var minX = alone.width, minY = alone.height, maxX = -1, maxY = -1
        for y in 0..<alone.height {
            for x in 0..<alone.width {
                let i = (y * alone.width + x) * 4
                let a = Double(alone.data[i + 3]) / 255
                // What the piece darkens on the stone beyond itself: its shadow.
                let before = empty.luma(i)
                let shade = before > 4 ? max(0, min(0.85, 1 - lit.luma(i) / before)) : 0
                let s = shade > 0.03 ? shade * (1 - a) : 0
                // The shadow under the piece (premultiplied, black): piece over shadow.
                let outA = a + s * (1 - a)
                for c in 0..<3 { alone.data[i + c] = UInt8(min(255, Double(alone.data[i + c]))) }
                alone.data[i + 3] = UInt8(min(255, (outA * 255).rounded()))
                if outA > 0.01 {
                    minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
                }
            }
        }
        guard maxX >= minX else { return nil }
        let rect = CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
        guard let image = alone.image(cropping: rect) else { return nil }
        return (image, CGPoint(x: minX, y: minY))
    }

    private func png(_ image: UIImage, _ url: URL) throws {
        try XCTUnwrap(image.pngData()).write(to: url)
    }
}
