import Foundation
import simd

/// The DNA strands that climb round the knight on Home's Chess DNA card (Alex, 2026-12-22, picked
/// "Around the knight"), as numbers only: the scene that draws them (`DNAKnightScene`) and the
/// tests both read their shape from here.
///
/// It is a true double helix: right-handed, as DNA is, its two strands half a turn apart and
/// joined by steps. Sizes are the knight's own: he stands 0.9 tall, his foot at zero, y up.
enum DNAHelix {
    /// How far the strands stand from the knight's middle.
    static let radius: Float = 0.545
    /// They start under his base and end over his ears.
    static let bottom: Float = -0.265
    static let top: Float = 1.275
    static let height: Float = top - bottom
    /// How far a strand turns on its way up, in radians: once round him for every 1.02 it climbs.
    static let turn: Float = 2 * .pi * height / 1.02
    /// Half a strand's thickness in its middle, and the share of its length over which it thins
    /// to a point at each end.
    static let thickness: Float = 0.0232
    static let taper: Float = 0.14
    /// How near the knight's middle a step beside him comes: just clear of his widest part.
    static let clearing: Float = 0.42

    enum Strand: CaseIterable {
        case gold, ruby

        /// The two stand half a turn apart.
        var start: Float { self == .gold ? 0 : .pi }
    }

    /// The angle a strand has turned to at `climb`, 0 at its foot and 1 at its tip.
    static func angle(_ climb: Float, _ strand: Strand) -> Float {
        climb * turn + strand.start
    }

    /// The middle of a strand at `climb`.
    static func point(_ climb: Float, _ strand: Strand) -> SIMD3<Float> {
        let a: Float = angle(climb, strand)
        return SIMD3<Float>(cos(a) * radius, bottom + climb * height, -sin(a) * radius)
    }

    /// 0 to 1, with a soft start and a soft end.
    static func smooth(_ value: Float) -> Float {
        let x: Float = min(max(value, 0), 1)
        return x * x * (3 - 2 * x)
    }

    // MARK: The steps

    /// What a lit step stands for.
    enum Mark: CaseIterable {
        /// The green step, over the knight's ears.
        case weapon
        /// The orange step, under his base.
        case leak
    }

    /// A step between the strands: a gold half and a ruby half.
    struct Step: Equatable {
        /// How far up the strands it sits, 0 to 1.
        let climb: Float
        /// Beside the knight the two halves stop short of him, each with a bead at its end. Under
        /// his base and over his ears they meet in the middle, at a small stone.
        let isOpen: Bool
        var mark: Mark?
    }

    static let steps: [Step] = (0..<17).map { (index: Int) -> Step in
        let climb: Float = 0.085 + 0.83 * Float(index) / 16
        let y: Float = bottom + climb * height
        let mark: Mark? = index == 14 ? .weapon : (index == 1 ? .leak : nil)
        return Step(climb: climb, isOpen: y > 0 && y < 0.965, mark: mark)
    }

    /// How far a strand climbs on while a step it has passed grows out to its full length. It is a
    /// little less than the way to the next step.
    static let sprout: Float = 0.05

    /// How high the strands stand with this many steps between them, the last one just complete.
    static func grown(steps count: Int) -> Float {
        steps[count - 1].climb + sprout
    }

    /// How much of one half of a step shows, 0 to 1. It grows out of its strand once the strand has
    /// climbed past it. An open one also draws back into its strand while that strand passes in
    /// front of the knight, so nothing ever crosses his face. `spin` is how far the strands have
    /// turned, in radians.
    static func reach(of step: Step, on strand: Strand, spin: Float, grown: Float) -> Float {
        let born: Float = smooth((grown - step.climb) / sprout)
        guard step.isOpen else { return born }
        // 1 is straight in front of him, -1 straight behind.
        let near: Float = -sin(angle(step.climb, strand) - spin)
        return born * (1 - smooth((near - 0.34) / 0.22))
    }

    // MARK: The shapes

    struct Mesh {
        var points: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var indices: [UInt16] = []
    }

    /// The corners of each ring of a thread, and the rings a full thread has.
    static let sides = 16
    static let rings = 240

    /// A strand as a round thread, thin at both ends, that has climbed as far as `grown`.
    static func thread(_ strand: Strand, grown: Float) -> Mesh {
        var mesh = Mesh()
        guard grown > 0 else { return mesh }
        let count: Int = max(8, Int((Float(rings) * grown).rounded()))
        for ring in 0...count {
            let climb: Float = grown * Float(ring) / Float(count)
            let a: Float = angle(climb, strand)
            let middle: SIMD3<Float> = point(climb, strand)
            // Out from the knight, along the strand, and across it.
            let out = SIMD3<Float>(cos(a), 0, -sin(a))
            let along: SIMD3<Float> = simd_normalize(SIMD3<Float>(-sin(a) * radius * turn, height, -cos(a) * radius * turn))
            let across: SIMD3<Float> = simd_cross(along, out)
            let toEnd: Float = min(climb, grown - climb) / taper
            let girth: Float = sin(min(max(toEnd, 0), 1) * .pi / 2)
            let half: Float = thickness * (0.05 + 0.95 * girth)
            for side in 0..<sides {
                let b: Float = 2 * .pi * Float(side) / Float(sides)
                let normal: SIMD3<Float> = cos(b) * out + sin(b) * across
                mesh.points.append(middle + half * normal)
                mesh.normals.append(normal)
            }
        }
        for ring in 0..<count {
            for side in 0..<sides {
                let next: Int = (side + 1) % sides
                let a = UInt16(ring * sides + side), b = UInt16(ring * sides + next)
                let c = a + UInt16(sides), d = b + UInt16(sides)
                mesh.indices += [a, b, c, b, d, c]
            }
        }
        return mesh
    }

    /// A small stone with eight flat faces, `size` from its middle to each point.
    static func gem(_ size: Float) -> Mesh {
        var mesh = Mesh()
        for x: Float in [1, -1] {
            for y: Float in [1, -1] {
                for z: Float in [1, -1] {
                    let tips: [SIMD3<Float>] = [SIMD3(x * size, 0, 0), SIMD3(0, y * size, 0), SIMD3(0, 0, z * size)]
                    // Wound so that every face looks outward.
                    let corners: [SIMD3<Float>] = x * y * z > 0 ? tips : tips.reversed()
                    let normal: SIMD3<Float> = simd_normalize(SIMD3<Float>(x, y, z))
                    for corner in corners {
                        mesh.indices.append(UInt16(mesh.points.count))
                        mesh.points.append(corner)
                        mesh.normals.append(normal)
                    }
                }
            }
        }
        return mesh
    }
}
