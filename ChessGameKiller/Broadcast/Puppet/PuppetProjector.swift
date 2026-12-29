import Foundation

/// A little film as whoever runs it needs it. `PuppetFilm` reads the real ones; a test can stand in for it.
protocol PuppetFilming: AnyObject {
    /// The painting is at this picture, or will be soon.
    func want(_ picture: Int)
    /// Whether there is something to show for this picture.
    func has(_ picture: Int) -> Bool
    /// Why nothing can be read of it. Nil while nothing went wrong.
    var failure: String? { get }
    /// He is seen no more.
    func close()
}

/// Runs the films in which the two show what they feel (`PuppetFelt`). The scene says when each of them
/// begins, and reading one takes a moment. So a film is opened as soon as the scene has it, a good second
/// before he is seen in it, and is read a little ahead of what is shown.
///
/// - One that is not there in time begins later: he sits at the table until then. Nobody ever vanishes.
/// - One that can't be read at all is done without: his puppet shows what he feels, as well as it can.
/// - Where there is nothing to wait at, because the scene opens on a game that is over, or because nobody
///   moves (Reduce Motion), the painting comes a moment later, and he is in it.
/// - One that nobody sees any more is put away.
struct PuppetProjector {
    /// So long he waits for his film before he shows what he feels without it, in the phone's seconds.
    static let patience = 4.0
    /// So long the painting itself waits.
    static let holdUp = 2.5
    /// A film stays ready for so long after it was last asked for: the chip may still be at the last pictures with it.
    static let lingers = 0.5

    /// By the name the scene calls them.
    private let films: [String: any PuppetFilming]
    /// When each film that is open was last asked for, on the phone's clock.
    private var asked: [String: Double] = [:]
    /// Since when somebody waits for his film.
    private var late: [PuppetSide: Double] = [:]
    /// When the painting last came by.
    private var cameBy: Double?

    init(_ films: [String: any PuppetFilming]) {
        self.films = films
    }

    /// The painting comes to the scene's time `t`: asked before the scene says what there is to paint.
    /// - Parameters:
    ///   - host: the phone's clock now.
    ///   - atOnce: he is to be in his film from the first picture on. Else he waits for it at the table.
    /// - Returns: whether it can be painted. If not, what is up stays for now.
    mutating func isReady(_ scene: PuppetScene, at t: Double, host: Double, atOnce: Bool) -> Bool {
        var ready = true
        // Nobody waits while the game is out of sight.
        if let cameBy, host - cameBy > Self.lingers { late = late.mapValues { $0 + host - cameBy } }
        cameBy = host
        for side in PuppetSide.allCases {
            guard let felt = scene.feels[side], t < (felt.until ?? .infinity) + PuppetFelt.goes else {
                late[side] = nil
                continue
            }
            let name = felt.film.film
            let picture = PuppetArt.Film(fps: felt.film.fps, pictures: felt.film.pictures).picture(after: t - felt.from)
            // (one that breaks off in the middle stands still there)
            guard let film = films[name], film.failure == nil || film.has(picture) else {
                scene.feelNothing(side, from: t)
                late[side] = nil
                continue
            }
            film.want(picture)
            asked[name] = host
            guard t >= felt.from, felt.until == nil, !film.has(picture) else {
                late[side] = nil
                continue
            }
            let since = late[side] ?? host
            late[side] = since
            if host - since >= (atOnce ? Self.holdUp : Self.patience) {
                scene.feelNothing(side, from: t)
                late[side] = nil
            } else if atOnce {
                ready = false
            } else {
                scene.feelLater(side, than: t)
            }
        }
        for (name, last) in asked where host - last > Self.lingers {
            films[name]?.close()
            asked[name] = nil
        }
        return ready
    }
}
