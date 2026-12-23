import simd
import XCTest
@testable import ChessGameKiller

/// The strands round the knight on Home's Chess DNA card, checked as numbers: that they are DNA
/// (right-handed, two strands half a turn apart), that nothing crosses the knight's face as they
/// turn, and that a strand climbs only as far as it has been asked to.
final class DNAHelixTests: XCTestCase {
    private let climbs: [Float] = stride(from: 0.02, through: 0.98, by: 0.04).map { Float($0) }

    /// Real DNA is a right-handed screw: seen from above, a strand turns against the clock on its
    /// way up, so in front of the knight it always runs up to the right.
    func testTheStrandsTurnTheWayDNADoes() {
        for strand in DNAHelix.Strand.allCases {
            for climb in climbs {
                let here: SIMD3<Float> = DNAHelix.point(climb, strand)
                let next: SIMD3<Float> = DNAHelix.point(climb + 0.002, strand)
                XCTAssertGreaterThan(next.y, here.y)
                let out = SIMD3<Float>(here.x, 0, here.z)
                XCTAssertGreaterThan(simd_cross(out, next - here).y, 0, "\(strand) at \(climb)")
                if here.z > 0.9 * DNAHelix.radius {
                    XCTAssertGreaterThan(next.x, here.x, "\(strand) in front of him at \(climb)")
                }
            }
        }
    }

    func testTheTwoStrandsStandHalfATurnApart() {
        for climb in climbs {
            let gold: SIMD3<Float> = DNAHelix.point(climb, .gold)
            let ruby: SIMD3<Float> = DNAHelix.point(climb, .ruby)
            XCTAssertEqual(simd_distance(gold, ruby), 2 * DNAHelix.radius, accuracy: 0.001)
            // The knight stands in the middle between them.
            let middle: SIMD3<Float> = (gold + ruby) / 2
            XCTAssertEqual(middle.x, 0, accuracy: 0.001)
            XCTAssertEqual(middle.z, 0, accuracy: 0.001)
        }
    }

    /// He stands 0.9 tall with his foot at zero: the green step is over his ears and the orange
    /// one under his base, where both can go straight across without touching him.
    func testTheWeaponIsOverHisEarsAndTheLeakUnderHisBase() throws {
        func height(_ step: DNAHelix.Step) -> Float { DNAHelix.bottom + step.climb * DNAHelix.height }
        XCTAssertEqual(DNAHelix.steps.map(\.climb), DNAHelix.steps.map(\.climb).sorted())
        let weapons = DNAHelix.steps.filter { $0.mark == .weapon }
        let leaks = DNAHelix.steps.filter { $0.mark == .leak }
        XCTAssertEqual(weapons.count, 1)
        XCTAssertEqual(leaks.count, 1)
        let weapon = try XCTUnwrap(weapons.first), leak = try XCTUnwrap(leaks.first)
        XCTAssertGreaterThan(height(weapon), 0.95)
        XCTAssertLessThan(height(leak), -0.05)
        for step in DNAHelix.steps where height(step) > 0 && height(step) < 0.95 {
            XCTAssertTrue(step.isOpen, "A step at \(height(step)) would go through him")
        }
    }

    /// All the way round, a step beside him is only seen while it is well to his side or behind him.
    func testNoStepCrossesHisFace() {
        for degree in 0..<360 {
            let spin: Float = Float(degree) * .pi / 180
            for step in DNAHelix.steps where step.isOpen {
                for strand in DNAHelix.Strand.allCases {
                    let share: Float = DNAHelix.reach(of: step, on: strand, spin: spin, grown: 1)
                    guard share > 0.01 else { continue }
                    // The end nearest to him, turned with the strands.
                    let angle: Float = DNAHelix.angle(step.climb, strand) - spin
                    let reach: Float = DNAHelix.radius - share * (DNAHelix.radius - DNAHelix.clearing)
                    let end = SIMD2<Float>(cos(angle) * reach, -sin(angle) * reach)
                    XCTAssertGreaterThanOrEqual(simd_length(SIMD3<Float>(end.x, 0, end.y)), DNAHelix.clearing - 0.001)
                    if end.y > 0 {
                        XCTAssertGreaterThan(abs(end.x), 0.38, "\(step.climb) on \(strand) at \(degree) degrees")
                    }
                }
            }
        }
    }

    /// Steps come out of a strand only once it has climbed past them.
    func testAStepWaitsForItsStrand() {
        for step in DNAHelix.steps where !step.isOpen {
            XCTAssertEqual(DNAHelix.reach(of: step, on: .gold, spin: 0, grown: step.climb), 0)
            XCTAssertEqual(DNAHelix.reach(of: step, on: .gold, spin: 0, grown: min(step.climb + 0.06, 1)), 1)
            XCTAssertEqual(DNAHelix.reach(of: step, on: .gold, spin: 0, grown: 1), 1)
        }
    }

    /// Strands asked for some steps show those whole and nothing of the next: a step left half out,
    /// its stone hanging in the air, looks broken.
    func testStrandsShowWholeSteps() {
        for count in 1...DNAHelix.steps.count {
            let grown: Float = DNAHelix.grown(steps: count)
            XCTAssertLessThan(grown, 1)
            for (index, step) in DNAHelix.steps.enumerated() {
                // With the knight out of the way, only its strand can hold a step back.
                let free = DNAHelix.Step(climb: step.climb, isOpen: false)
                let shown: Float = DNAHelix.reach(of: free, on: .gold, spin: 0, grown: grown)
                XCTAssertEqual(shown, index < count ? 1 : 0, accuracy: 0.001, "Step \(index) of \(count)")
            }
        }
    }

    func testAStrandClimbsOnlyAsFarAsItIsAsked() throws {
        XCTAssertTrue(DNAHelix.thread(.gold, grown: 0).indices.isEmpty)
        for grown: Float in [0.05, 0.12, 0.5, 1] {
            for strand in DNAHelix.Strand.allCases {
                let mesh = DNAHelix.thread(strand, grown: grown)
                let top: Float = try XCTUnwrap(mesh.points.map(\.y).max())
                let low: Float = try XCTUnwrap(mesh.points.map(\.y).min())
                XCTAssertEqual(top, DNAHelix.bottom + grown * DNAHelix.height, accuracy: 0.01)
                XCTAssertEqual(low, DNAHelix.bottom, accuracy: 0.01)
                XCTAssertLessThan(mesh.points.count, Int(UInt16.max))
            }
        }
    }

    /// Every little face of a strand and of a stone looks outward, or it would be drawn as a hole.
    func testEveryFaceLooksOutward() {
        let shapes: [(String, DNAHelix.Mesh)] = [
            ("gold", DNAHelix.thread(.gold, grown: 1)), ("ruby", DNAHelix.thread(.ruby, grown: 0.4)),
            ("stone", DNAHelix.gem(0.02)),
        ]
        for (name, mesh) in shapes {
            XCTAssertEqual(mesh.points.count, mesh.normals.count)
            for normal in mesh.normals {
                XCTAssertEqual(simd_length(normal), 1, accuracy: 0.001)
            }
            var wrong = 0
            for start in stride(from: 0, to: mesh.indices.count, by: 3) {
                let corner: [Int] = mesh.indices[start..<start + 3].map { Int($0) }
                let a = mesh.points[corner[0]], b = mesh.points[corner[1]], c = mesh.points[corner[2]]
                let normal: SIMD3<Float> = mesh.normals[corner[0]] + mesh.normals[corner[1]] + mesh.normals[corner[2]]
                if simd_dot(simd_cross(b - a, c - a), normal) <= 0 { wrong += 1 }
            }
            XCTAssertEqual(wrong, 0, name)
        }
    }
}
