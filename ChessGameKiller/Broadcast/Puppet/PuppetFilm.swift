import AVFoundation
import Metal

/// One of the little films in which a player shows what he feels when a game is over (`PuppetFelt`),
/// read picture by picture as the painting comes to them.
///
/// Its file has the player's colors in the upper half of each picture, and in the lower half how solid
/// each of them is, in gray. A picture goes to the graphics chip as the phone's own film reader gives it,
/// its light and its color apart, and the shader puts the two halves together (`PuppetShader`).
///
/// The film keeps no time of its own: the painting asks for the picture it shows at this moment, and the
/// film reads a few ahead of that (`PuppetReel`), away from the main thread and from the painting's desk.
final class PuppetFilm: PuppetFilming, @unchecked Sendable {
    /// One picture on the graphics chip: its light, and its color at half the size.
    struct Picture {
        let light: MTLTexture
        let color: MTLTexture
    }

    let url: URL
    /// The size of a picture, both halves together.
    let width: Int
    let height: Int
    private let device: MTLDevice
    /// So often in a row it is tried before it counts as broken.
    private let tries: Int
    /// Where the film is read.
    private let desk = DispatchQueue(label: "broadcast.puppet.film", qos: .userInitiated, autoreleaseFrequency: .workItem)
    /// Holds what the main thread, the painting's desk and the film's own share: all up to `track`.
    private let lock = NSLock()
    private var reel: PuppetReel
    private var pictures = [Picture?](repeating: nil, count: PuppetReel.places)
    private var isOpen = false
    /// The film's desk is at work, or about to be.
    private var isReading = false
    /// Why nothing can be read of it. Then it stays as it is.
    private var broken: String?
    /// How often in a row it could not be read: the phone takes a reader away when the app leaves the screen, and has
    /// none to give when it is very busy. It is tried again when the painting next asks for a picture, but not before
    /// this moment.
    private var stumbles = 0
    private var restsUntil: DispatchTime?
    /// Which picture the commands under way were given, so that all that is drawn with them shows the same one.
    private var given: (commands: ObjectIdentifier, place: Int)?

    // The film's desk's own. (A track does not hold on to the film it is of.)
    private var opened: (film: AVAsset, track: AVAssetTrack)?
    private var reader: (whole: AVAssetReader, pictures: AVAssetReaderTrackOutput)?

    /// Nothing is read before it is wanted.
    init(_ url: URL, film: PuppetRig.Feeling, on device: MTLDevice, tries: Int = PuppetFilm.tries) {
        self.url = url
        self.device = device
        self.tries = tries
        width = Int(film.box[2])
        height = 2 * Int(film.box[3])
        reel = PuppetReel(pictures: film.pictures)
    }

    deinit {
        reader?.whole.cancelReading()
    }

    // MARK: For the painter, on the main thread

    /// The painting is at this picture, or will be soon: it is read, and a few after it.
    func want(_ picture: Int) {
        lock.lock()
        isOpen = true
        reel.want(picture)
        if let rests = restsUntil, DispatchTime.now() >= rests { restsUntil = nil }
        lock.unlock()
        goOn()
    }

    /// Whether there is something to show for this picture: itself, or the newest before it.
    func has(_ picture: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return reel.place(for: picture) != nil
    }

    /// Why nothing can be read of it. Nil while nothing went wrong.
    var failure: String? {
        lock.lock()
        defer { lock.unlock() }
        return broken
    }

    /// He is seen no more: the film is put away until it is wanted again.
    func close() {
        lock.lock()
        let was = isOpen
        isOpen = false
        restsUntil = nil
        lock.unlock()
        if was { goOn() }
    }

    // MARK: For the painting's desk

    /// What to show for this picture, kept until these commands are done: the newest that is no later. Where
    /// the painting has gone on meanwhile, and that one's place was needed, the first after it.
    func take(_ picture: Int, until commands: MTLCommandBuffer) -> Picture? {
        let name = ObjectIdentifier(commands)
        lock.lock()
        defer { lock.unlock() }
        if let given, given.commands == name { return pictures[given.place] }
        guard let place = reel.place(for: picture) ?? reel.placeAfter(picture), let shown = pictures[place] else { return nil }
        reel.took(place)
        given = (name, place)
        commands.addCompletedHandler { [weak self] _ in self?.giveBack(place, by: name) }
        return shown
    }

    private func giveBack(_ place: Int, by commands: ObjectIdentifier) {
        lock.lock()
        reel.gaveBack(place)
        // (other commands may be given the same name once these are gone)
        if given?.commands == commands { given = nil }
        lock.unlock()
        // There may be room for the next one now.
        goOn()
    }

    // MARK: On the film's own desk

    private func goOn() {
        lock.lock()
        let idle = !isReading && broken == nil && restsUntil == nil
        if idle { isReading = true }
        lock.unlock()
        if idle { desk.async { [self] in read() } }
    }

    /// Reads what is needed now, and then rests until it is asked again (`goOn`).
    private func read() {
        while true {
            lock.lock()
            guard isOpen else {
                reel.clear()
                pictures = pictures.map { _ in nil }
                stumbles = 0
                restsUntil = nil
                isReading = false
                lock.unlock()
                putReaderAway()
                return
            }
            let step = reel.step()
            if step == .rest {
                for place in reel.spare { pictures[place] = nil }
                let isRead = reel.isRead
                isReading = false
                lock.unlock()
                if isRead { putReaderAway() }
                return
            }
            if step == .rewind { reel.rewind() }
            lock.unlock()

            if step == .rewind {
                putReaderAway()
                continue
            }
            guard let opened else { return find() }
            do {
                if reader == nil { reader = try Self.reader(of: opened) }
                guard let next = try nextPicture() else {
                    // It is shorter than its kit says.
                    lock.lock()
                    let some = reel.ended()
                    lock.unlock()
                    if some { continue }
                    return stop("no picture in it")
                }
                if case let .read(place) = step {
                    let picture = try fill(place, with: next)
                    lock.lock()
                    pictures[place] = picture
                    reel.filled(place)
                    stumbles = 0
                    lock.unlock()
                } else {
                    lock.lock()
                    reel.passed()
                    lock.unlock()
                }
            } catch {
                return stumble(error)
            }
        }
    }

    /// Ten tries take about a quarter of a minute. Whoever is to be seen in it waits longer than that at his table
    /// (`PuppetProjector.patience`), so it is known by then what became of it.
    static let tries = 10
    /// How long it rests after so many tries, in seconds: longer each time.
    static func rest(after stumbles: Int) -> Double { min(2, 0.125 * pow(2, Double(stumbles))) }

    /// It could not be read just now. It will be read from its beginning again, and until then the latest picture stays.
    private func stumble(_ error: Error) {
        putReaderAway()
        lock.lock()
        reel.rewind()
        stumbles += 1
        let isEnough = stumbles >= tries, isClosed = !isOpen
        restsUntil = .now() + Self.rest(after: stumbles)
        isReading = isClosed
        lock.unlock()
        if isClosed { return read() }       // (it is to be put away)
        if isEnough { stop("\(error)") }
    }

    private func putReaderAway() {
        reader?.whole.cancelReading()
        reader = nil
    }

    private func stop(_ why: String) {
        lock.lock()
        broken = String(why.prefix(160))
        isReading = false
        lock.unlock()
        NSLog("The living painting can't read %@: %@", url.lastPathComponent, why)
    }

    /// Opens the file. That takes a moment, and the reading goes on when it is there.
    private func find() {
        let film = AVURLAsset(url: url)
        film.loadTracks(withMediaType: .video) { [self] tracks, error in
            desk.async { [self] in
                guard let tracks else { return stumble(error ?? Trouble.cannotRead("it can't be opened")) }
                guard let track = tracks.first else { return stop("no film in it") }
                opened = (film, track)
                read()
            }
        }
    }

    private enum Trouble: Error {
        case cannotRead(String), wrongSize(Int, Int), noMemory
    }

    private static func reader(of opened: (film: AVAsset, track: AVAssetTrack)) throws -> (whole: AVAssetReader, pictures: AVAssetReaderTrackOutput) {
        let whole = try AVAssetReader(asset: opened.film)
        let pictures = AVAssetReaderTrackOutput(track: opened.track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
        ])
        pictures.alwaysCopiesSampleData = false
        guard whole.canAdd(pictures) else { throw Trouble.cannotRead("its pictures can't be read") }
        whole.add(pictures)
        guard whole.startReading() else { throw whole.error ?? Trouble.cannotRead("it can't be started") }
        return (whole, pictures)
    }

    /// Nil at the end of the film.
    private func nextPicture() throws -> CVPixelBuffer? {
        guard let reader else { return nil }
        while let sample = reader.pictures.copyNextSampleBuffer() {
            if let picture = CMSampleBufferGetImageBuffer(sample) { return picture }
        }
        guard reader.whole.status == .completed else { throw reader.whole.error ?? Trouble.cannotRead("it stopped") }
        return nil
    }

    /// Copies a picture onto the graphics chip, into a place nobody reads.
    private func fill(_ place: Int, with picture: CVPixelBuffer) throws -> Picture {
        // A film keeps its pictures in blocks. A phone that hands them over with the last blocks whole has a few pixels
        // too many at the right and at the bottom: they are left out.
        let most = 0..<64
        guard most.contains(CVPixelBufferGetWidth(picture) - width), most.contains(CVPixelBufferGetHeight(picture) - height),
              CVPixelBufferGetPlaneCount(picture) == 2 else {
            throw Trouble.wrongSize(CVPixelBufferGetWidth(picture), CVPixelBufferGetHeight(picture))
        }
        lock.lock()
        let old = pictures[place]
        lock.unlock()
        let sheet = try old ?? blank()
        CVPixelBufferLockBaseAddress(picture, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(picture, .readOnly) }
        for (plane, texture) in [sheet.light, sheet.color].enumerated() {
            guard let pixels = CVPixelBufferGetBaseAddressOfPlane(picture, plane) else { throw Trouble.noMemory }
            texture.replace(region: MTLRegionMake2D(0, 0, texture.width, texture.height), mipmapLevel: 0,
                            withBytes: pixels, bytesPerRow: CVPixelBufferGetBytesPerRowOfPlane(picture, plane))
        }
        return sheet
    }

    private func blank() throws -> Picture {
        func texture(_ format: MTLPixelFormat, _ width: Int, _ height: Int) throws -> MTLTexture {
            let plan = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width, height: height, mipmapped: false)
            guard let texture = device.makeTexture(descriptor: plan) else { throw Trouble.noMemory }
            return texture
        }
        return Picture(light: try texture(.r8Unorm, width, height), color: try texture(.rg8Unorm, width / 2, height / 2))
    }
}
