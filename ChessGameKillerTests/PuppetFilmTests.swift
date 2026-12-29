import AVFoundation
import Metal
import XCTest
@testable import ChessGameKiller

/// The little films in which the players show what they feel when a game is over, as the app has them: each
/// is what its hall's kit says, is read picture by picture (`PuppetFilm`), and comes out of the graphics chip
/// in its own colors. When they are read, and what happens when one is late, is checked in `PuppetReelTests`.
@MainActor
final class PuppetFilmTests: XCTestCase {
    /// A machine without a graphics chip can prove nothing about the drawing: its tests are skipped.
    private func needChip() throws {
        try XCTSkipIf(PuppetKit.chip == nil, "No graphics chip on this machine")
    }

    private struct TookTooLong: Error {
        let what: String
    }

    /// Waits for the film's own desk.
    private func wait(for what: String, seconds: Double = 20, until isDone: () throws -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < deadline {
            if try isDone() { return }
            try await Task.sleep(for: .milliseconds(3))
        }
        XCTFail("Waited \(seconds) s for \(what)")
        throw TookTooLong(what: what)
    }

    /// The films of a hall, as its kit names them.
    private func films(of hall: BroadcastHall) throws -> [PuppetRig.Feeling] {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "puppet-\(hall.rawValue)-rig", withExtension: "json"), hall.rawValue)
        let rig = try JSONDecoder().decode(PuppetRig.self, from: Data(contentsOf: url))
        return rig.figures.values.flatMap { ($0.feelings ?? [:]).values }.sorted { $0.film < $1.film }
    }

    private func url(of film: PuppetRig.Feeling, in hall: BroadcastHall) throws -> URL {
        try XCTUnwrap(Bundle.main.url(forResource: "puppet-\(hall.rawValue)-\(film.film)", withExtension: "mp4"), "\(hall.rawValue): \(film.film) is not in the app")
    }

    // MARK: Reading a film the plain way

    /// Reads it from its beginning, for as long as `look` wants to see more.
    /// - Parameter kind: how each picture is to come out. Nil: as it lies in the file.
    /// - Returns: whether it was read to its end.
    @discardableResult
    private func read(_ film: AVAsset, _ track: AVAssetTrack, as kind: OSType?, _ look: (CMSampleBuffer) throws -> Bool) throws -> Bool {
        let reader = try AVAssetReader(asset: film)
        let pictures = AVAssetReaderTrackOutput(track: track, outputSettings: kind.map { [kCVPixelBufferPixelFormatTypeKey as String: $0] })
        reader.add(pictures)
        XCTAssertTrue(reader.startReading(), "\(String(describing: reader.error))")
        while let picture = pictures.copyNextSampleBuffer() {
            guard try look(picture) else {
                reader.cancelReading()
                return false
            }
        }
        return reader.status == .completed
    }

    /// One plane of a picture, or all of one that has no planes: its bytes, without what is left over at each line's end.
    private func bytes(_ sample: CMSampleBuffer, plane: Int? = nil, each: Int) throws -> [UInt8] {
        let picture = try XCTUnwrap(CMSampleBufferGetImageBuffer(sample))
        CVPixelBufferLockBaseAddress(picture, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(picture, .readOnly) }
        let start: UnsafeMutableRawPointer?, row: Int, width: Int, height: Int
        if let plane {
            start = CVPixelBufferGetBaseAddressOfPlane(picture, plane)
            row = CVPixelBufferGetBytesPerRowOfPlane(picture, plane)
            (width, height) = (CVPixelBufferGetWidthOfPlane(picture, plane), CVPixelBufferGetHeightOfPlane(picture, plane))
        } else {
            start = CVPixelBufferGetBaseAddress(picture)
            row = CVPixelBufferGetBytesPerRow(picture)
            (width, height) = (CVPixelBufferGetWidth(picture), CVPixelBufferGetHeight(picture))
        }
        let all = UnsafeRawBufferPointer(start: try XCTUnwrap(start), count: row * height)
        var out = [UInt8]()
        out.reserveCapacity(width * each * height)
        for y in 0..<height { out.append(contentsOf: all[(y * row)..<(y * row + width * each)]) }
        return out
    }

    private func bytes(_ texture: MTLTexture, each: Int) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: texture.width * texture.height * each)
        texture.getBytes(&out, bytesPerRow: texture.width * each, from: MTLRegionMake2D(0, 0, texture.width, texture.height), mipmapLevel: 0)
        return out
    }

    // MARK: What is in the app

    /// Every hall has four films, and each has the size, the speed and the number of pictures that its kit counts on.
    func testEveryFilmIsWhatItsKitSays() async throws {
        for hall in BroadcastHall.allCases {
            let films = try films(of: hall)
            XCTAssertEqual(films.map(\.film), ["player-lost", "player-won", "rival-lost", "rival-won"], hall.rawValue)
            for film in films {
                let what = "\(hall.rawValue), \(film.film)"
                let asset = AVURLAsset(url: try url(of: film, in: hall))
                let tracks = try await asset.loadTracks(withMediaType: .video)
                let track = try XCTUnwrap(tracks.first, what)
                let size = try await track.load(.naturalSize), speed = try await track.load(.nominalFrameRate)
                XCTAssertEqual(size, CGSize(width: film.box[2], height: 2 * film.box[3]), "\(what): his colors above, how solid he is below")
                XCTAssertEqual(Double(speed), film.fps, accuracy: 0.5, what)
                var count = 0
                let isWhole = try read(asset, track, as: nil) { sample in
                    count += CMSampleBufferGetNumSamples(sample)
                    return true
                }
                XCTAssertTrue(isWhole, what)
                XCTAssertEqual(count, film.pictures, "\(what): how many pictures it has")
                XCTAssertGreaterThan(Double(film.pictures) / film.fps, 1, "\(what): long enough to see how he feels")
            }
        }
    }

    // MARK: Reading them as the painting does

    /// Picture after picture comes at its turn, each with the very numbers that are in the file, and the last one stays.
    func testEachPictureComesInItsTurn() async throws {
        try needChip()
        let shop = try PuppetKit.shop.get(), hall = BroadcastHall.hunter
        let film = try XCTUnwrap(films(of: hall).min { $0.box[2] * $0.box[3] < $1.box[2] * $1.box[3] })
        let asset = AVURLAsset(url: try url(of: film, in: hall)), last = film.pictures - 1
        let tracks = try await asset.loadTracks(withMediaType: .video)
        // The first twenty of them, and the last.
        var there: [Int: (light: [UInt8], color: [UInt8])] = [:], n = 0
        try read(asset, try XCTUnwrap(tracks.first), as: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange) { sample in
            if n < 20 || n == last { there[n] = (try bytes(sample, plane: 0, each: 1), try bytes(sample, plane: 1, each: 2)) }
            n += 1
            return true
        }
        XCTAssertEqual(there.count, 21)

        let reel = PuppetFilm(asset.url, film: film, on: shop.device)
        XCTAssertFalse(reel.has(0), "nothing is read before it is asked for")
        for (n, expected) in there.sorted(by: { $0.key < $1.key }) {
            try await wait(for: "picture \(n)") {
                reel.want(n)
                let commands = try XCTUnwrap(shop.queue.makeCommandBuffer())
                defer { commands.commit() }
                guard let shown = reel.take(n, until: commands) else { return false }
                XCTAssertTrue(reel.take(n, until: commands)?.light === shown.light, "The same commands get the same picture")
                return bytes(shown.light, each: 1) == expected.light && bytes(shown.color, each: 2) == expected.color
            }
        }
        XCTAssertNil(reel.failure)

        // Once it is put away there is nothing left of it, until it is wanted again.
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(reel.has(last))
        reel.close()
        try await wait(for: "the film to be put away") { !reel.has(last) }
        reel.want(0)
        try await wait(for: "the film to begin again") { reel.has(0) }
    }

    /// A phone may hand its pictures over with the film's last blocks whole, a few pixels too big: what is too much is left out.
    func testAPictureAFewPixelsTooBigIsStillShown() async throws {
        try needChip()
        let shop = try PuppetKit.shop.get(), hall = BroadcastHall.hunter
        let film = try XCTUnwrap(films(of: hall).min { $0.box[2] * $0.box[3] < $1.box[2] * $1.box[3] })
        // A player a little narrower and lower than the film he is read from.
        let whole = Int(film.box[2]), width = whole - 6, height = 2 * (Int(film.box[3]) - 4)
        let small = PuppetRig.Feeling(film: film.film, box: [film.box[0], film.box[1], Double(width), Double(height / 2)],
                                      pictures: film.pictures, fps: film.fps, on: nil, join: nil, grid: nil, loose: nil,
                                      start: nil, breath: nil, sway: nil, period: nil)
        let asset = AVURLAsset(url: try url(of: film, in: hall)), tracks = try await asset.loadTracks(withMediaType: .video)
        var light: [UInt8] = []
        try read(asset, try XCTUnwrap(tracks.first), as: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange) { sample in
            light = try bytes(sample, plane: 0, each: 1)
            return false
        }
        XCTAssertEqual(light.count, whole * 2 * Int(film.box[3]))

        let reel = PuppetFilm(asset.url, film: small, on: shop.device)
        try await wait(for: "its first picture") {
            reel.want(0)
            return reel.has(0) || reel.failure != nil
        }
        let commands = try XCTUnwrap(shop.queue.makeCommandBuffer())
        defer { commands.commit() }
        let shown = try XCTUnwrap(reel.take(0, until: commands), reel.failure ?? "nothing to show")
        XCTAssertEqual(shown.light.width, width)
        XCTAssertEqual(shown.light.height, height)
        var expected: [UInt8] = []
        for y in 0..<height { expected.append(contentsOf: light[(y * whole)..<(y * whole + width)]) }
        XCTAssertTrue(bytes(shown.light, each: 1) == expected, "It is the upper left part of the picture in the file")
    }

    /// A film that isn't one says so, and is left alone from then on.
    func testAFilmThatCantBeReadSaysSo() async throws {
        try needChip()
        let film = try XCTUnwrap(films(of: .cub).first), device = try PuppetKit.shop.get().device
        // A picture, nothing at all, and a film of another size.
        let other = try XCTUnwrap(films(of: .hunter).first { $0.box[2] != film.box[2] })
        let wrong = try url(of: other, in: .hunter)
        for url in [try XCTUnwrap(Bundle.main.url(forResource: "puppet-cub-plate", withExtension: "jpg")),
                    URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("no-such-film.mp4"), wrong] {
            let reel = PuppetFilm(url, film: film, on: device, tries: 3), began = ContinuousClock.now
            try await wait(for: "\(url.lastPathComponent) to fail") {
                reel.want(0)
                return reel.failure != nil
            }
            if url == wrong { XCTAssertGreaterThan(ContinuousClock.now - began, .milliseconds(740), "it is tried again, and once more") }
            XCTAssertFalse(reel.has(0))
            reel.close()
            reel.want(1)
            try await Task.sleep(for: .milliseconds(20))
            XCTAssertNotNil(reel.failure)
            XCTAssertFalse(reel.has(1))
        }
    }

    /// A phone that is busy may have no reader to give, so he does not give up at once. But he knows what became of it while
    /// one still waits for him.
    func testItIsTriedForAWhile() {
        let rests = (1..<PuppetFilm.tries).map(PuppetFilm.rest)
        XCTAssertEqual(rests.first, 0.25)
        XCTAssertTrue(zip(rests, rests.dropFirst()).allSatisfy(<=), "\(rests)")
        XCTAssertGreaterThan(rests.reduce(0, +), 10)
        XCTAssertLessThan(rests.reduce(0, +), PuppetProjector.patience * 0.7)
    }

    // MARK: On the graphics chip

    /// The shader puts a picture's two halves together: his own colors, as the phone's film player would show them,
    /// and he is solid, soft or not there as the lower half says.
    func testHeIsDrawnInHisOwnColors() async throws {
        try needChip()
        for (hall, name) in [(BroadcastHall.berserker, "rival-lost"), (.ashenKing, "player-won")] {
            let what = "\(hall.rawValue), \(name)"
            let film = try XCTUnwrap(films(of: hall).first { $0.film == name })
            let asset = AVURLAsset(url: try url(of: film, in: hall)), n = 30
            let tracks = try await asset.loadTracks(withMediaType: .video), track = try XCTUnwrap(tracks.first, what)
            func only(as kind: OSType, _ look: (CMSampleBuffer) throws -> [UInt8]) throws -> [UInt8] {
                var found: [UInt8] = [], at = 0
                try read(asset, track, as: kind) { sample in
                    if at == n { found = try look(sample) }
                    at += 1
                    return at <= n
                }
                return found
            }
            // As the phone converts it by itself: blue, green, red and one more to a pixel. And its light alone.
            let expected = try only(as: kCVPixelFormatType_32BGRA) { try bytes($0, each: 4) }
            let light = try only(as: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange) { try bytes($0, plane: 0, each: 1) }
            let width = Int(film.box[2]), height = Int(film.box[3])
            XCTAssertEqual(expected.count, width * 2 * height * 4, what)
            XCTAssertEqual(light.count, width * 2 * height, what)

            // Asked for at once, no earlier one is ever up.
            let reel = PuppetFilm(asset.url, film: film, on: try PuppetKit.shop.get().device)
            reel.want(n)
            try await wait(for: "picture \(n)") { reel.has(n) }
            let drawn = try draw(reel, film, picture: n)

            var off = 0.0, solid = 0, clear = 0, wrong = 0
            for i in 0..<width * height {
                // How solid: the lower half's gray. A film is never kept to the last number, so what is nearly
                // black is not there, and what is nearly white is all there.
                let gray = (Double(light[width * height + i]) - 16) * 255 / 219, alpha = min(1, max(0, (gray - 3) / 249))
                if abs(Double(drawn[i * 4 + 3]) - alpha * 255) > 2 { wrong += 1 }
                if alpha == 0 { clear += 1 }
                guard alpha == 1 else { continue }
                solid += 1
                for c in 0..<3 { off += abs(Double(drawn[i * 4 + c]) - Double(expected[i * 4 + c])) }
            }
            XCTAssertGreaterThan(solid, width * height / 8, "\(what): he is in it")
            XCTAssertGreaterThan(clear, width * height / 50, "\(what): and there is something round him")
            XCTAssertEqual(wrong, 0, "\(what): places that are not as solid as they should be")
            // (the phone may blur the colors, which are kept at half the size, in its own way)
            XCTAssertLessThan(off / Double(3 * max(1, solid)), 2, "\(what): his colors")
        }
    }

    /// Draws one picture of a film as the painting does, a pixel of it on a pixel of the canvas, over nothing.
    private func draw(_ reel: PuppetFilm, _ film: PuppetRig.Feeling, picture n: Int) throws -> [UInt8] {
        let (device, queue, library) = try PuppetKit.shop.get()
        let (x, y, w, h) = (film.box[0], film.box[1], film.box[2], film.box[3]), width = Int(w), height = Int(h)
        let numbers = PuppetDrawList.quad + PuppetDrawList.indices(cols: 1, rows: 1, painted: [true])
        var art = PuppetArt(texture: 0, width: w, height: h, cols: 1, rows: 1, indexStart: 6, indexCount: 6)
        art.film = PuppetArt.Film(fps: film.fps, pictures: film.pictures)
        var moment = PuppetMoment()
        PuppetDrawList.build([.film(name: film.film, cols: 1, rows: 1, vertices: [x, y, x + w, y, x, y + h, x + w, y + h],
                                    alpha: 1, seconds: Double(n) / film.fps)], art: [film.film: art], numbers: numbers, plate: nil, into: &moment)
        XCTAssertEqual(moment.draws.map(\.picture), [n])
        let place = PuppetDrawList.placement(frame: (x: -x, y: -y, width: 1920, height: 1080), view: (width: w, height: h))
        var lies: SIMD4<Float> = [place.scaleX, place.scaleY, place.offsetX, place.offsetY]

        let plan = MTLRenderPipelineDescriptor()
        plan.vertexFunction = library.makeFunction(name: "puppetCorner")
        plan.fragmentFunction = library.makeFunction(name: "puppetFilm")
        plan.colorAttachments[0].pixelFormat = .bgra8Unorm
        let paint = try device.makeRenderPipelineState(descriptor: plan)
        let size = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        size.usage = [.renderTarget]
        size.storageMode = .private
        let canvas = try XCTUnwrap(device.makeTexture(descriptor: size))
        let row = (width * 4 + 255) / 256 * 256
        let page = try XCTUnwrap(device.makeBuffer(length: row * height, options: .storageModeShared))
        let corners = try XCTUnwrap(device.makeBuffer(length: 12, options: .storageModeShared))
        corners.contents().copyMemory(from: Array(numbers[6..<12]), byteCount: 12)

        let commands = try XCTUnwrap(queue.makeCommandBuffer())
        let shown = try XCTUnwrap(reel.take(n, until: commands))
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = canvas
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        let brush = try XCTUnwrap(commands.makeRenderCommandEncoder(descriptor: pass))
        brush.setRenderPipelineState(paint)
        brush.setVertexBytes(moment.vertices, length: moment.vertices.count * MemoryLayout<Float>.stride, index: 0)
        brush.setVertexBytes(&lies, length: MemoryLayout<SIMD4<Float>>.stride, index: 1)
        brush.setFragmentTexture(shown.light, index: 0)
        brush.setFragmentTexture(shown.color, index: 1)
        brush.drawIndexedPrimitives(type: .triangle, indexCount: 6, indexType: .uint16, indexBuffer: corners, indexBufferOffset: 0)
        brush.endEncoding()
        let copy = try XCTUnwrap(commands.makeBlitCommandEncoder())
        copy.copy(from: canvas, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                  sourceSize: MTLSize(width: width, height: height, depth: 1),
                  to: page, destinationOffset: 0, destinationBytesPerRow: row, destinationBytesPerImage: row * height)
        copy.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        XCTAssertNil(commands.error)
        let all = UnsafeRawBufferPointer(start: page.contents(), count: row * height)
        var out = [UInt8]()
        out.reserveCapacity(width * height * 4)
        for y in 0..<height { out.append(contentsOf: all[(y * row)..<(y * row + width * 4)]) }
        return out
    }
}
