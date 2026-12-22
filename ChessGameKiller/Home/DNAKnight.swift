import Metal
import SceneKit
import SwiftUI
import UIKit

/// How far the strands round the knight have climbed, and which of their steps are lit.
struct DNAStrands: Hashable {
    /// 1 is all the way up, once your style is named. Until then, a step more for every game read.
    var grown: Float = 1
    /// The green step over his ears stands for your weapon, the orange one under his base for
    /// your leak. Without one, that step is like the others.
    var weapon = true
    var leak = true
}

/// The app's own black and gold knight with two DNA strands, gold and ruby, turning round him.
/// Home's Chess DNA card shows it (Alex, 2026-12-22: "place in the DNA strands around it").
final class DNAKnightScene {
    /// One full turn of the strands, in seconds.
    private static let turnTime: TimeInterval = 7.7
    /// How long the strands take to climb the whole way up him.
    private static let climbTime: TimeInterval = 1.5
    /// Where in their turn the strands start, and rest when nothing moves: both clear of his face.
    private static let rest: Float = 0.77
    /// Under tests nothing moves: a turn that never ends would keep their pictures waiting on it.
    static let mayMove = PieceSetShowcaseScene.mayTurn
    /// How high the strands have climbed before the player since the app opened: they climb once,
    /// and not again each time Home comes back.
    private static var seen: Float = 0

    /// Half of a step, held at its strand: its own x runs from the strand to the knight's middle.
    private struct Half {
        let step: DNAHelix.Step
        let strand: DNAHelix.Strand
        let node: SCNNode
    }

    /// A speck of gold dust, rising past him and fading at both ends of its way.
    private struct Speck {
        let node: SCNNode
        let x: Float, z: Float
        let start: Float, sway: Float, glow: Float
        /// How often it rises while the strands turn once: a whole number, so the loop has no seam.
        let rises: Float
    }

    var strands: DNAStrands {
        didSet { if strands != oldValue { light() } }
    }

    private let scene = SCNScene()
    private let eye = SCNNode()
    /// From the knight toward the player.
    private var toPlayer = SIMD3<Float>(0, 0, 1)
    /// Everything that turns round him.
    private let helix = SCNNode()
    private var threads: [DNAHelix.Strand: SCNNode] = [:]
    private var halves: [Half] = []
    private var gems: [(step: DNAHelix.Step, node: SCNNode)] = []
    private var sparks: [DNAHelix.Strand: SCNNode] = [:]
    private var dust: [Speck] = []
    /// The parts of the weapon's and the leak's steps, with what each is made of unlit.
    private var marked: [(mark: DNAHelix.Mark, node: SCNNode, plain: SCNMaterial)] = []

    /// How far the strands stand now, and how far they are on their way to.
    private var grown: Float
    private var goal: Float
    private var wantsMoving = false
    private var holds = false
    private var powerObservers: [NSObjectProtocol] = []

    init(_ strands: DNAStrands, assets: SculptedAssets = .shared) {
        self.strands = strands
        let climbs: Bool = Self.mayMove && !UIAccessibility.isReduceMotionEnabled
        grown = climbs ? min(Self.seen, strands.grown) : strands.grown
        goal = grown
        scene.isPaused = true
        scene.background.contents = UIColor.clear
        buildEye()
        buildLights(assets)
        buildKnight(assets)
        buildThreads()
        buildSteps()
        buildSparks()
        buildDust()
        scene.rootNode.addChildNode(helix)
        light()
        grow(to: grown)
        pose(turn: Self.rest)
    }

    deinit {
        for observer in powerObservers { NotificationCenter.default.removeObserver(observer) }
    }

    // MARK: The live picture

    /// The picture on the card. It draws only while something in it moves.
    private(set) lazy var view: ShowcaseSCNView = makeView()

    private func makeView() -> ShowcaseSCNView {
        let view = ShowcaseSCNView(frame: CGRect(x: 0, y: 0, width: 180, height: 250), options: nil)
        // Off screen it holds still; back on screen it moves again if it should.
        view.onWindow = { [weak self] in
            guard let self else { return }
            self.setMoving(self.wantsMoving)
        }
        view.scene = scene
        view.pointOfView = eye
        view.backgroundColor = .clear
        view.isOpaque = false
        view.isJitteringEnabled = false
        view.autoenablesDefaultLighting = false
        // The whole card is one button.
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        applyPower(to: view)
        for name in [ProcessInfo.thermalStateDidChangeNotification, Notification.Name.NSProcessInfoPowerStateDidChange] {
            powerObservers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self, weak view] _ in
                guard let self, let view else { return }
                self.applyPower(to: view)
            })
        }
        let turning = SCNAction.customAction(duration: Self.turnTime) { [weak self] _, elapsed in
            self?.pose(turn: Self.rest + Float(Double(elapsed) / Self.turnTime))
        }
        helix.runAction(.repeatForever(turning), forKey: "turn")
        return view
    }

    /// As the 3D boards do: 60 frames a second, or 30 with lighter smoothing on a hot phone or
    /// in Low Power Mode.
    private func applyPower(to view: SCNView) {
        let holdsBack: Bool = PowerPolicy.systemConstrained()
        view.preferredFramesPerSecond = PowerPolicy.framesPerSecond(constrained: holdsBack)
        view.antialiasingMode = holdsBack ? .multisampling2X : .multisampling4X
    }

    /// It moves only while the card is in sight and motion is welcome.
    func setMoving(_ moving: Bool) {
        wantsMoving = moving
        let on: Bool = moving && !UIAccessibility.isReduceMotionEnabled && view.window != nil && !holds
        if scene.isPaused == on { scene.isPaused = !on }
    }

    /// The strands climb from where the player last saw them to where they stand now, a warm
    /// spark at the tip of each. With Reduce Motion on they simply stand there.
    func climb() {
        let next: Float = strands.grown
        Self.seen = next
        guard next != goal else { return }
        goal = next
        helix.removeAction(forKey: "climb")
        let from: Float = grown
        guard next > from, !UIAccessibility.isReduceMotionEnabled else {
            grow(to: next)
            pose(turn: Self.rest)
            return
        }
        let duration: TimeInterval = max(0.6, Self.climbTime * Double(next - from))
        let climbing = SCNAction.customAction(duration: duration) { [weak self] _, elapsed in
            let share: Float = DNAHelix.smooth(Float(Double(elapsed) / duration))
            self?.grow(to: from + (next - from) * share)
        }
        helix.runAction(climbing, forKey: "climb")
        if DNATapProbe.held {
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
                self.holds = true
                self.setMoving(self.wantsMoving)
            }
        }
    }

    // MARK: The still picture

    private static var stills: [String: UIImage] = [:]

    /// The picture at rest, drawn once with no view and kept: for tests, whose pictures can't wait
    /// for a live 3D view.
    static func still(_ strands: DNAStrands, size: CGSize, scale: CGFloat) -> UIImage? {
        let pixels = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let key = "\(strands.grown)-\(strands.weapon)-\(strands.leak)-\(Int(pixels.width))x\(Int(pixels.height))"
        if let kept = stills[key] { return kept }
        guard pixels.width > 1, pixels.height > 1, SculptedAssets.shared.isLoaded,
              let device = MTLCreateSystemDefaultDevice() else { return nil }
        let drawn = DNAKnightScene(strands)
        let renderer = SCNRenderer(device: device, options: nil)
        renderer.scene = drawn.scene
        renderer.pointOfView = drawn.eye
        renderer.autoenablesDefaultLighting = false
        let image = renderer.snapshot(atTime: 0, with: pixels, antialiasingMode: .multisampling4X)
        guard let cgImage = image.cgImage else { return nil }
        let still = UIImage(cgImage: cgImage, scale: scale, orientation: .up)
        stills[key] = still
        return still
    }

    // MARK: Moving

    /// Stands everything where it belongs at one moment of the turn; `turn` counts whole turns.
    /// It runs on the renderer's own thread while the strands move.
    private func pose(turn: Float) {
        DNATapProbe.posed()
        let spin: Float = turn * 2 * .pi
        let turned = simd_quatf(angle: -spin, axis: SculptedCamera.up)
        helix.simdOrientation = turned
        for half in halves {
            Self.show(half.node, DNAHelix.reach(of: half.step, on: half.strand, spin: spin, grown: grown))
        }
        for gem in gems {
            Self.show(gem.node, DNAHelix.reach(of: gem.step, on: .gold, spin: spin, grown: grown))
        }
        // The sparks ride the tips while the strands have still to climb, and go out at the top.
        let warm: Float = min(grown / 0.03, (1 - grown) / 0.06, 1) * (0.86 + 0.14 * sin(spin * 2))
        for (strand, node) in sparks {
            node.isHidden = warm < 0.01
            node.opacity = Self.asLight(warm)
            node.simdPosition = turned.act(DNAHelix.point(grown, strand)) + 0.05 * toPlayer
        }
        for speck in dust {
            let way: Float = (speck.start + turn * speck.rises).truncatingRemainder(dividingBy: 1)
            let aside: Float = 0.035 * sin(way * 2 * .pi + speck.sway)
            speck.node.simdPosition = SIMD3<Float>(speck.x + aside, -0.36 + 1.66 * way, speck.z)
            speck.node.opacity = Self.asLight(speck.glow * sin(way * .pi))
        }
    }

    /// How much light looks this bright, both 0 to 1. The glows are added up as light, before the
    /// screen's own curve, where half as much still looks nearly three quarters as bright.
    private static func asLight(_ bright: Float) -> CGFloat {
        CGFloat(pow(max(bright, 0), 2.2))
    }

    /// Shows this much of a part, from nothing at 0 to all of it at 1.
    private static func show(_ node: SCNNode, _ share: Float) {
        let hidden: Bool = share < 0.01
        if node.isHidden != hidden { node.isHidden = hidden }
        if !hidden, node.simdScale.x != share { node.simdScale = SIMD3<Float>(repeating: share) }
    }

    /// Draws both strands as far as this.
    private func grow(to share: Float) {
        grown = share
        for (strand, node) in threads {
            let mesh = DNAHelix.thread(strand, grown: share)
            node.geometry = mesh.indices.isEmpty ? nil : Self.geometry(mesh, strand == .gold ? Self.gold : Self.ruby)
        }
    }

    /// Lights the weapon's step and the leak's, when there is one.
    private func light() {
        for part in marked {
            let lit: Bool = part.mark == .weapon ? strands.weapon : strands.leak
            let stone: SCNMaterial = part.mark == .weapon ? Self.green : Self.orange
            part.node.geometry?.materials = [lit ? stone : part.plain]
            (part.node.geometry as? SCNCylinder)?.radius = Self.rodRadius * (lit ? 1.25 : 1)
        }
    }

    // MARK: Building

    /// A long lens a little above him, close enough that the strands fill the picture's height.
    private func buildEye() {
        let lens = SCNCamera()
        lens.fieldOfView = 20
        lens.projectionDirection = .vertical
        lens.zNear = 1
        lens.zFar = 20
        lens.wantsHDR = false
        eye.camera = lens
        let elevation: Float = 9 * .pi / 180
        let target = SIMD3<Float>(0, 0.465, 0)
        let distance: Float = 0.9 / tan(10 * .pi / 180)
        toPlayer = SIMD3<Float>(0, sin(elevation), cos(elevation))
        eye.simdPosition = target + distance * toPlayer
        eye.simdLook(at: target, up: SculptedCamera.up, localFront: SCNNode.simdLocalFront)
        scene.rootNode.addChildNode(eye)
        // The far side of the strands sinks into the card's dark, so the near side stands out.
        scene.fogColor = UIColor(red: 0.039, green: 0.031, blue: 0.027, alpha: 1)
        scene.fogDensityExponent = 1
        scene.fogStartDistance = CGFloat(distance - 0.1)
        scene.fogEndDistance = CGFloat(distance + 1.55)
    }

    /// The gilded set's own studio with its key from the upper left and its cool rim, and a warm
    /// light from the front that keeps his black from going flat on the black card.
    private func buildLights(_ assets: SculptedAssets) {
        scene.lightingEnvironment.contents = assets.environment(.gilded)
        scene.lightingEnvironment.intensity = 2.6
        let lights: [(CGFloat, UIColor, SIMD3<Float>)] = [
            (730, UIColor(red: 1, green: 0.977, blue: 0.945, alpha: 1), SIMD3(-6, 9, 5)),
            (760, UIColor(red: 0.906, green: 0.94, blue: 1, alpha: 1), SIMD3(7, 4, -6)),
            (143, UIColor(red: 1, green: 0.915, blue: 0.767, alpha: 1), SIMD3(3, 1, 8)),
        ]
        for (intensity, color, position) in lights {
            let lamp = SCNLight()
            lamp.type = .directional
            lamp.intensity = intensity
            lamp.color = color
            let node = SCNNode()
            node.light = lamp
            node.simdPosition = position
            node.simdLook(at: .zero, up: SculptedCamera.up, localFront: SCNNode.simdLocalFront)
            scene.rootNode.addChildNode(node)
        }
    }

    /// The gilded set's dark knight, turned a little toward the player.
    private func buildKnight(_ assets: SculptedAssets) {
        let knight = assets.makePiece(.knight, color: .black, look: .gilded)
        let gem: SCNMaterial = assets.material(.gem, for: .black, look: .gilded)
        // In stones of his own: the boards share the set's.
        for part in knight.childNodes {
            guard let shape = part.geometry?.copy() as? SCNGeometry else { continue }
            shape.materials = shape.materials.map { (stone: SCNMaterial) -> SCNMaterial in
                stone === gem ? Self.amber : Self.toned(stone.copy() as? SCNMaterial ?? stone)
            }
            part.geometry = shape
        }
        knight.simdOrientation = simd_quatf(angle: -0.32, axis: SculptedCamera.up)
        scene.rootNode.addChildNode(knight)
    }

    private func buildThreads() {
        for strand in DNAHelix.Strand.allCases {
            let node = SCNNode()
            helix.addChildNode(node)
            threads[strand] = node
        }
    }

    private static let rodRadius: CGFloat = 0.0078

    private func buildSteps() {
        for step in DNAHelix.steps {
            for strand in DNAHelix.Strand.allCases {
                let paint: SCNMaterial = strand == .gold ? Self.fineGold : Self.fineRuby
                let length: Float = step.isOpen ? DNAHelix.radius - DNAHelix.clearing : DNAHelix.radius
                let half = SCNNode()
                half.simdPosition = DNAHelix.point(step.climb, strand)
                half.simdOrientation = simd_quatf(angle: DNAHelix.angle(step.climb, strand) + .pi, axis: SculptedCamera.up)
                let rod = SCNCylinder(radius: Self.rodRadius, height: CGFloat(length))
                rod.radialSegmentCount = 12
                let bar = add(rod, paint, to: half, at: SIMD3<Float>(length / 2, 0, 0), mark: step.mark)
                // A cylinder stands along y; the step lies along x.
                bar.simdOrientation = simd_quatf(angle: -.pi / 2, axis: SIMD3<Float>(0, 0, 1))
                if step.isOpen {
                    let bead = SCNSphere(radius: 0.0132)
                    bead.segmentCount = 14
                    add(bead, paint, to: half, at: SIMD3<Float>(length, 0, 0), mark: nil)
                }
                helix.addChildNode(half)
                halves.append(Half(step: step, strand: strand, node: half))
            }
            if !step.isOpen {
                let stone = Self.geometry(DNAHelix.gem(0.0185), Self.pearl)
                let middle = SIMD3<Float>(0, DNAHelix.bottom + step.climb * DNAHelix.height, 0)
                gems.append((step, add(stone, Self.pearl, to: helix, at: middle, mark: step.mark)))
            }
        }
    }

    @discardableResult
    private func add(_ geometry: SCNGeometry, _ paint: SCNMaterial, to parent: SCNNode, at position: SIMD3<Float>,
                     mark: DNAHelix.Mark?) -> SCNNode {
        geometry.materials = [paint]
        let node = SCNNode(geometry: geometry)
        node.simdPosition = position
        parent.addChildNode(node)
        if let mark { marked.append((mark, node, paint)) }
        return node
    }

    private func buildSparks() {
        for strand in DNAHelix.Strand.allCases {
            let node = glow(0.28, SIMD3<Float>(1, 0.807, 0.42), MarkImages.spark)
            scene.rootNode.addChildNode(node)
            sparks[strand] = node
        }
    }

    /// Sixteen specks, always the same ones.
    private func buildDust() {
        var seed = 7
        func next() -> Float {
            seed = seed * 16807 % 2147483647
            return Float(seed) / 2147483647
        }
        for _ in 0..<16 {
            let size: Float = 0.0035 + next() * 0.0045
            let x: Float = (next() * 2 - 1) * 0.62
            let z: Float = (next() * 2 - 1) * 0.5
            let start: Float = next()
            let rises: Float = next() < 0.5 ? 1 : 2
            let sway: Float = next() * 2 * .pi
            let bright: Float = 0.35 + next() * 0.6
            let node = glow(CGFloat(size) * 3.4, SIMD3<Float>(0.896, 0.624, 0.238), MarkImages.speck)
            scene.rootNode.addChildNode(node)
            dust.append(Speck(node: node, x: x, z: z, start: start, sway: sway, glow: bright, rises: rises))
        }
    }

    /// A soft round light, `width` across, that always faces the player. `color` is plain light, and
    /// `mask` says how bright each point of it looks: taken for the light itself, a halo's faint rim
    /// would stand out as the hard edge of a disc.
    private func glow(_ width: CGFloat, _ color: SIMD3<Float>, _ mask: UIImage) -> SCNNode {
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = mask
        material.diffuse.mipFilter = .linear
        material.blendMode = .alpha
        material.writesToDepthBuffer = false
        material.shaderModifiers = [.fragment: """
            float glowLight = _output.color.a * pow(_surface.diffuse.a, 1.2);
            _output.color = float4(float3(\(color.x), \(color.y), \(color.z)) * glowLight, glowLight);
            """]
        let plane = SCNPlane(width: width, height: width)
        plane.materials = [material]
        let node = SCNNode(geometry: plane)
        node.simdOrientation = eye.simdOrientation
        node.renderingOrder = 10
        node.castsShadow = false
        return node
    }

    private static func geometry(_ mesh: DNAHelix.Mesh, _ paint: SCNMaterial) -> SCNGeometry {
        func source(_ list: [SIMD3<Float>], _ semantic: SCNGeometrySource.Semantic) -> SCNGeometrySource {
            SCNGeometrySource(data: list.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: semantic,
                              vectorCount: list.count, usesFloatComponents: true, componentsPerVector: 3,
                              bytesPerComponent: MemoryLayout<Float>.size, dataOffset: 0,
                              dataStride: MemoryLayout<SIMD3<Float>>.stride)
        }
        let geometry = SCNGeometry(sources: [source(mesh.points, .vertex), source(mesh.normals, .normal)],
                                   elements: [SCNGeometryElement(indices: mesh.indices, primitiveType: .triangles)])
        geometry.materials = [paint]
        return geometry
    }

    // MARK: What it is made of

    // The gilded set's satin gold and a ruby beside it, each with a faint light of its own, so
    // neither reflects the dark studio to black. The fine steps glow a little more than the strands.

    private static let gold = stone((1, 0.865, 0.618), metalness: 1, roughness: 0.25, coat: 0.5, coatRoughness: 0.08,
                                    glow: (0.424, 0.315, 0.143))
    private static let fineGold = stone((1, 0.865, 0.618), metalness: 1, roughness: 0.22, coat: 0.5, coatRoughness: 0.08,
                                        glow: (0.561, 0.422, 0.2))
    private static let ruby = stone((0.761, 0.161, 0.251), metalness: 0.55, roughness: 0.18, coat: 1, coatRoughness: 0.03,
                                    glow: (0.314, 0.02, 0.059))
    private static let fineRuby = stone((0.761, 0.161, 0.251), metalness: 0.55, roughness: 0.18, coat: 1, coatRoughness: 0.03,
                                        glow: (0.471, 0.043, 0.114))
    private static let pearl = stone((1, 0.945, 0.824), metalness: 0.2, roughness: 0.15, coat: 1, coatRoughness: 0.03,
                                     glow: (0.427, 0.326, 0.153))
    private static let green = stone((0.247, 0.839, 0.541), metalness: 0.2, roughness: 0.25, coat: 1, coatRoughness: 0.03,
                                     glow: (0.117, 0.586, 0.338))
    private static let orange = stone((1, 0.541, 0.361), metalness: 0.2, roughness: 0.25, coat: 1, coatRoughness: 0.03,
                                      glow: (0.793, 0.304, 0.117))
    /// His eyes. The set's own would turn from amber to salmon by the curve below.
    private static let amber = stone((1, 0.81, 0.506), metalness: 0, roughness: 0.1, coat: 1, coatRoughness: 0.02,
                                     glow: (0.954, 0.7, 0.33))

    private static func stone(_ color: (CGFloat, CGFloat, CGFloat), metalness: CGFloat, roughness: CGFloat, coat: CGFloat,
                              coatRoughness: CGFloat, glow: (CGFloat, CGFloat, CGFloat)) -> SCNMaterial {
        let material = SculptedAssets.pbr(UIColor(red: color.0, green: color.1, blue: color.2, alpha: 1), roughness: roughness,
                                          metalness: metalness, coat: coat, coatRoughness: coatRoughness)
        material.emission.contents = UIColor(red: glow.0, green: glow.1, blue: glow.2, alpha: 1)
        return toned(material)
    }

    /// How everything here takes the light, by the curve made for showing products in 3D (Khronos'
    /// PBR Neutral): it lifts the haze off the darks, so black lacquer stays black on the black card
    /// and the ruby stays deep, and it eases the brightest gold where it would clip to white.
    private static func toned(_ material: SCNMaterial) -> SCNMaterial {
        var shading = material.shaderModifiers ?? [:]
        shading[.fragment] = """
            float3 toneLit = _output.color.rgb;
            float toneLow = min(toneLit.r, min(toneLit.g, toneLit.b));
            toneLit -= toneLow < 0.08 ? toneLow - 6.25 * toneLow * toneLow : 0.04;
            float tonePeak = max(toneLit.r, max(toneLit.g, toneLit.b));
            if (tonePeak > 0.76) {
                float toneTop = 1.0 - 0.0576 / (tonePeak - 0.52);
                toneLit *= toneTop / tonePeak;
                toneLit = mix(toneLit, float3(toneTop), 1.0 - 1.0 / (0.15 * (tonePeak - toneTop) + 1.0));
            }
            _output.color.rgb = toneLit;
            """
        material.shaderModifiers = shading
        return material
    }
}

/// The knight and his strands as Home's Chess DNA card shows them. They turn only while the card
/// is on the screen, and climb the first time enough of it can be seen.
struct DNAKnight: View {
    let strands: DNAStrands
    /// Its emblem stands in if the sculpted pieces could not be loaded.
    let style: ChessDNA.Style?

    @Environment(\.weatherRests) private var covered
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.displayScale) private var displayScale
    @State private var sight = Sight.out
    @State private var isReady = false
    @State private var still: UIImage?

    /// How much of the picture the player can see.
    enum Sight {
        case out, partly, well

        /// `window` is the part of the page on the screen, in the picture's own coordinates; nil
        /// when the picture is on no page that scrolls. The bottom bar hides the page's last strip.
        init(_ size: CGSize, window: CGRect?) {
            guard let window else {
                self = .well
                return
            }
            guard window.maxY > 0, window.minY < size.height else {
                self = .out
                return
            }
            let shown: CGFloat = window.maxY - HomeBottomFade.barReach
            self = shown >= size.height * 0.8 && window.minY <= size.height * 0.5 ? .well : .partly
        }
    }

    private struct Drawing: Hashable {
        let strands: DNAStrands
        let width: CGFloat, height: CGFloat, scale: CGFloat
    }

    var body: some View {
        GeometryReader { geo in
            let size: CGSize = geo.size
            // The clear ground is always there. The picture at first is not, and a task on a view
            // that isn't there never runs.
            Color.clear
                .overlay { picture }
                .task(id: Drawing(strands: strands, width: size.width, height: size.height, scale: displayScale)) {
                    await prepare(size)
                }
        }
        .onGeometryChange(for: Sight.self) { proxy in
            Sight(proxy.size, window: proxy.bounds(of: .scrollView))
        } action: { sight = $0; DNATapProbe.note("sight \($0)") }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var picture: some View {
        if DNATapProbe.gone {
            Color.clear
        } else if !SculptedAssets.shared.isLoaded {
            HomeAuroraJewel(style: style)
                .frame(width: 88, height: 88)
        } else if isReady {
            let moving: Bool = sight != .out && !covered && scenePhase == .active
            DNAKnightLive(strands: strands, moving: moving, climbs: moving && sight == .well)
                .transition(.opacity)
        } else if let still {
            Image(uiImage: still)
                .resizable()
        }
    }

    private func prepare(_ size: CGSize) async {
        guard SculptedAssets.shared.isLoaded, !isReady else { return }
        guard DNAKnightScene.mayMove else {
            still = DNAKnightScene.still(strands, size: size, scale: displayScale)
            return
        }
        // Once Home has settled, so that making the 3D view never costs its opening a frame.
        try? await Task.sleep(for: .seconds(0.8))
        guard !Task.isCancelled else { return }
        DNATapProbe.note("ready")
        withAnimation(.easeOut(duration: 0.4)) { isReady = true }
    }
}

private struct DNAKnightLive: UIViewRepresentable {
    let strands: DNAStrands
    let moving: Bool
    let climbs: Bool

    func makeCoordinator() -> DNAKnightScene { DNAKnightScene(strands) }

    func makeUIView(context: Context) -> ShowcaseSCNView { context.coordinator.view }

    func updateUIView(_ view: ShowcaseSCNView, context: Context) {
        let scene = context.coordinator
        DNATapProbe.note("update, moving \(moving), climbs \(climbs)")
        scene.strands = strands
        scene.setMoving(moving)
        if climbs { scene.climb() }
    }

    static func dismantleUIView(_ view: ShowcaseSCNView, coordinator: DNAKnightScene) {
        coordinator.setMoving(false)
    }
}
