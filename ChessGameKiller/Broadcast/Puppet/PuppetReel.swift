import Foundation

/// Which pictures of a little film are kept ready, and what its reader has to do next (`PuppetFilm`).
///
/// The film is read from its first picture to its last, a few pictures ahead of the painting. Each picture
/// lies in one of a few places on the graphics chip. A place is used again once its picture is out of date
/// and the chip no longer reads it. The last picture stays for as long as the film is open.
///
/// Nothing here knows Metal or reads a file, so it can be checked anywhere.
struct PuppetReel: Equatable {
    /// Two pictures of the painting may be under way at a time, one film picture is on show, and three
    /// wait for their moment.
    static let places = 6
    static let ahead = 3
    /// A phone that can't read as fast as the film runs shows every so many pictures, not none at all.
    static let atLeastEvery = 8

    /// What the reader has to do.
    enum Step: Equatable {
        /// Nothing for now: all that is needed is there, or every place is taken.
        case rest
        /// The film has to be read from its first picture again.
        case rewind
        /// The next picture comes too late to be seen: read it and let it go.
        case pass
        /// Read the next picture into this place.
        case read(into: Int)
    }

    private struct Place: Equatable {
        /// Which picture lies there. Nil while it is empty, or being filled.
        var picture: Int?
        /// How many of the painting's pictures that are under way need it.
        var readers = 0
    }

    /// How many pictures the film has.
    private(set) var pictures: Int
    private var places = [Place](repeating: Place(), count: PuppetReel.places)
    /// The picture the reader comes to next.
    private(set) var next = 0
    /// The picture the painting shows at the moment.
    private var wanted = 0

    init(pictures: Int) {
        self.pictures = max(1, pictures)
    }

    /// The painting has come to this picture.
    mutating func want(_ picture: Int) {
        wanted = min(max(0, picture), pictures - 1)
    }

    /// The place of the newest picture that is no later than this one. Nil when there is none yet.
    func place(for picture: Int) -> Int? {
        places.indices.filter { (places[$0].picture ?? .max) <= picture }.max { places[$0].picture! < places[$1].picture! }
    }

    /// The place of the first picture after this one.
    func placeAfter(_ picture: Int) -> Int? {
        places.indices.filter { (places[$0].picture ?? -1) > picture }.min { places[$0].picture! < places[$1].picture! }
    }

    /// What the reader has to do now. A place that it is to fill counts as empty until it is (`filled`).
    mutating func step() -> Step {
        let shown = place(for: wanted), latest = shown.flatMap { places[$0].picture }
        if latest == nil, next > wanted { return .rewind }
        // (what is on show is the last one, or there is enough ahead)
        guard next < pictures, next <= wanted + Self.ahead else { return .rest }
        if next < wanted, latest.map({ next - $0 < Self.atLeastEvery }) ?? true { return .pass }
        let spare = places.indices.first { n in
            guard n != shown, places[n].readers == 0 else { return false }
            guard let picture = places[n].picture else { return true }
            // Out of date, or left over from before the film was rewound.
            return picture >= next || picture < (latest ?? 0)
        }
        guard let spare else { return .rest }
        places[spare].picture = nil
        return .read(into: spare)
    }

    /// The next picture lies in its place now.
    mutating func filled(_ place: Int) {
        places[place].picture = next
        next += 1
    }

    /// The next picture was let go.
    mutating func passed() {
        next += 1
    }

    /// The reader begins at the first picture again. What lies in its place stays until it is needed.
    mutating func rewind() {
        next = 0
    }

    /// The film turned out to be shorter than its kit says: the picture before this one is its last.
    /// - Returns: false when it has none at all.
    mutating func ended() -> Bool {
        guard next > 0 else { return false }
        pictures = next
        wanted = min(wanted, pictures - 1)
        return true
    }

    /// One of the painting's pictures needs what lies in this place, until `gaveBack`.
    mutating func took(_ place: Int) {
        places[place].readers += 1
    }

    mutating func gaveBack(_ place: Int) {
        places[place].readers = max(0, places[place].readers - 1)
    }

    /// All of it has been read.
    var isRead: Bool { next >= pictures }

    /// The places that will not be needed any more: once the last picture is on show, all the others.
    var spare: [Int] {
        guard let last = place(for: wanted), places[last].picture == pictures - 1, wanted == pictures - 1 else { return [] }
        return places.indices.filter { $0 != last && places[$0].readers == 0 }
    }

    /// Every place is empty, and the film is at its beginning. What the chip still reads it gives back later.
    mutating func clear() {
        for n in places.indices { places[n].picture = nil }
        next = 0
        wanted = 0
    }
}
