import AVFoundation
import SwiftUI
import UIKit

/// One figure's films on screen: two player layers, one over the other, so a film can fade
/// into the next. Every loop starts and ends on the same pose, so the fade is only seen when
/// a film is cut short (a move made while the figure was mid-gesture), and then as a quick
/// settle. The challenger's view is cut to his shape by a mask.
final class BroadcastFilmView: UIView {
    private let players = [AVPlayer(), AVPlayer()]
    private let screens = [AVPlayerLayer(), AVPlayerLayer()]
    /// The screen on show. The other one is loaded with the next film.
    private var front = 0
    /// Counts the films asked for, so anything that finishes late leaves a newer one alone.
    private var showing = 0
    /// The newest film is loaded but its first frame isn't on its screen yet.
    private var arriving = false
    /// How many frames it has been asked for its picture (`played`).
    private var asked = 0
    /// Follows the newest film, frame by frame (`played`).
    private var watch: (player: AVPlayer, token: Any)?
    private var endWatch: NSObjectProtocol?
    /// What is still to come in the newest film: the moment it comes up, the hoofs, and the moment
    /// the next film is due.
    private var ahead: (onShow: (() -> Void)?, stamps: [Double], handover: Double?) = (nil, [], nil)
    /// The film playing, or about to: its end is the one that counts.
    private var current: AVPlayerItem?
    private var paused = false
    /// Hidden with nothing playing (`setAside`), until the next film is asked for.
    private var resting = false
    /// When the fade under way is over. A film asked for during it waits those few frames:
    /// the screen it needs is still showing through.
    private var fadeEnds: CFTimeInterval = 0
    /// How long that fade takes.
    private var fadeLasts: CFTimeInterval = 0
    /// Which film each screen holds.
    private var clips: [BroadcastClip?] = [nil, nil]
    /// When the view began to fade aside, and how long that takes. Nil while it is there.
    private var aside: (began: CFTimeInterval, lasts: CFTimeInterval)?

    /// The mask's layers: the figure's own shape, then each strip of table.
    private let maskRoot = CALayer()
    private var strips: [CALayer] = []
    /// The strips that are part of his shape just now, by their number.
    private(set) var openStrips: Set<Int> = []

    /// Called when a film is about to end (see `show`), or has ended.
    var onEnd: (() -> Void)?
    /// Called when a hoof comes down in the film (`BroadcastClip.stamps`).
    var onStamp: (() -> Void)?

    /// - Parameter masks: the figure's shape first, then any strips that can be added to it.
    ///   Empty shows the whole film.
    init(masks: [UIImage] = []) {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        for (player, screen) in zip(players, screens) {
            player.isMuted = true
            player.actionAtItemEnd = .pause
            player.allowsExternalPlayback = false
            // The game keeps the screen awake while a clock runs; the films don't on their own.
            player.preventsDisplaySleepDuringVideoPlayback = false
            screen.player = player
            screen.videoGravity = .resize
            screen.opacity = 0
            layer.addSublayer(screen)
        }
        if let shape = masks.first {
            maskRoot.addSublayer(Self.maskLayer(shape))
            strips = masks.dropFirst().map(Self.maskLayer)
            for strip in strips {
                strip.opacity = 0
                maskRoot.addSublayer(strip)
            }
            layer.mask = maskRoot
        }
        // Should a film ever run out with no call before its end, the next one still follows.
        endWatch = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification, object: nil, queue: .main
        ) { [weak self] note in
            let ended = note.object as? AVPlayerItem
            MainActor.assumeIsolated {
                guard let self, let ended, ended === self.current else { return }
                self.onEnd?()
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    deinit {
        if let endWatch { NotificationCenter.default.removeObserver(endWatch) }
        if let watch { watch.player.removeTimeObserver(watch.token) }
    }

    private static func maskLayer(_ image: UIImage) -> CALayer {
        let layer = CALayer()
        layer.contents = image.cgImage
        layer.contentsGravity = .resize
        return layer
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for screen in screens { screen.frame = bounds }
        maskRoot.frame = bounds
        for sublayer in maskRoot.sublayers ?? [] { sublayer.frame = bounds }
        CATransaction.commit()
    }

    /// Plays a film from its start, fading it in over the one on show.
    /// - Parameters:
    ///   - clip: which film of the script it is, for those who ask what is on show (`shown`).
    ///   - handover: seconds into the film when `onEnd` is called, a little before
    ///     its true end, so the next film is already running as this one finishes and nothing
    ///     (the rain least of all) ever stands still. Nil for a film that holds its last frame.
    ///   - onShow: called as the film comes up, unless a newer one is asked for before that.
    func show(_ url: URL, clip: BroadcastClip? = nil, fade: CFTimeInterval, handover: Double?, onShow: (() -> Void)? = nil) {
        showing += 1
        current = nil
        let number = showing
        let wait = fadeEnds - CACurrentMediaTime()
        guard wait > 0 else {
            start(url, clip: clip, number: number, fade: fade, handover: handover, onShow: onShow)
            return
        }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(wait + 0.02))
            guard let self, number == self.showing else { return }
            self.start(url, clip: clip, number: number, fade: fade, handover: handover, onShow: onShow)
        }
    }

    private func start(_ url: URL, clip: BroadcastClip?, number: Int, fade: CFTimeInterval, handover: Double?, onShow: (() -> Void)?) {
        let back = 1 - front
        let player = players[back]
        resting = false
        forgetWatch()
        let item = FilmProbe.timed("AVPlayerItem") { AVPlayerItem(url: url) }
        current = item
        arriving = true
        asked = 0
        FilmProbe.timed("replaceCurrentItem") { player.replaceCurrentItem(with: item) }
        setOpacity(0, of: screens[back], over: 0)
        clips[back] = clip
        ahead = (onShow, clip?.stamps ?? [], handover.flatMap { $0.isFinite && $0 > 0.05 ? $0 : nil })
        // Asked frame by frame how far it is, rather than told at a few moments: a busy phone can
        // step over a moment, and an ending, which waited for its first one only, then never came up.
        let token = FilmProbe.timed("addPeriodicTimeObserver") { player.addPeriodicTimeObserver(forInterval: Self.frame, queue: .main) { [weak self, weak item] _ in
            MainActor.assumeIsolated {
                guard let self, let item, number == self.showing else { return }
                self.played(FilmProbe.timed("item.currentTime") { item.currentTime().seconds }, on: back, number: number, fade: fade)
            }
        } }
        watch = (player, token)
        if !paused { FilmProbe.timed("play") { player.play() } }
        // TEMPORARY
        let who = clip?.resource ?? "sky"
        FilmProbe.note("ASK \(who) #\(number) on \(back) paused \(paused)")
        let probe = player.addBoundaryTimeObserver(forTimes: [NSValue(time: Self.frame)], queue: .main) {
            MainActor.assumeIsolated { FilmProbe.note("BOUNDARY \(who) #\(number)") }
        }
        probes.append((player, probe))
        Task { @MainActor [weak self] in
            for _ in 0..<60 {
                guard let self, number == self.showing, self.arriving else { return }
                FilmProbe.note("WAIT \(who) #\(number) " + FilmProbe.state(player, self.screens[back]))
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }
    private var probes: [(player: AVPlayer, token: Any)] = []

    private static let frame = CMTime(value: 1, timescale: 24)

    /// The newest film has come this far.
    private func played(_ seconds: Double, on index: Int, number: Int, fade: CFTimeInterval) {
        // The film is shown once it is truly playing, never on a frame left over from the last
        // film this screen held, and once its screen has a picture: a busy phone's can be a moment
        // late, and what lies under the films would show through. For two seconds of asking at most.
        guard seconds > 0.04 else { return }
        if arriving {
            asked += 1
            guard FilmProbe.timed("isReadyForDisplay", { screens[index].isReadyForDisplay }) || asked > 48 else { return }
            FilmProbe.note("SHOW \(clips[index]?.resource ?? "sky") #\(number) " + FilmProbe.state(players[index], screens[index]))
            reveal(index, number: number, fade: fade)
            let onShow = ahead.onShow
            ahead.onShow = nil
            onShow?()
        }
        setStrips(at: seconds)
        while let hoof = ahead.stamps.first, seconds >= hoof {
            ahead.stamps.removeFirst()
            onStamp?()
        }
        if let handover = ahead.handover, seconds >= handover {
            ahead.handover = nil
            onEnd?()
        }
    }

    private func reveal(_ index: Int, number: Int, fade: CFTimeInterval) {
        guard number == showing, arriving else { return }
        arriving = false
        let old = front
        front = index
        fadeEnds = CACurrentMediaTime() + fade
        fadeLasts = fade
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        screens[index].zPosition = 1
        screens[old].zPosition = 0
        CATransaction.commit()
        CATransaction.begin()
        CATransaction.setAnimationDuration(fade)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeInEaseOut))
        CATransaction.setCompletionBlock { [weak self] in
            // The film underneath rests once it is covered, unless a newer one has taken its screen.
            guard let self, number == self.showing, self.front == index else { return }
            self.players[old].pause()
            self.setOpacity(0, of: self.screens[old], over: 0)
        }
        screens[index].opacity = 1
        CATransaction.commit()
    }

    private func forgetWatch() {
        if let watch { FilmProbe.timed("removeTimeObserver") { watch.player.removeTimeObserver(watch.token) } }
        watch = nil
        for probe in probes { probe.player.removeTimeObserver(probe.token) }
        probes = []
        ahead = (nil, [], nil)
    }

    private func setOpacity(_ opacity: Float, of layer: CALayer, over seconds: CFTimeInterval) {
        CATransaction.begin()
        CATransaction.setDisableActions(seconds <= 0)
        CATransaction.setAnimationDuration(seconds)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeInEaseOut))
        layer.opacity = opacity
        CATransaction.commit()
    }

    /// Adds the strip of table his arm goes out over to the figure's shape, and takes it away again
    /// (`BroadcastClip.strip`). By the film's own time: his other films are black there.
    private func setStrips(at seconds: Double) {
        let strip = clips[front]?.strip
        for index in strips.indices {
            let on = strip.map { $0.wide == (index == 1) && seconds >= $0.from && seconds < ($0.to ?? .infinity) } ?? false
            guard on != openStrips.contains(index) else { continue }
            if on { openStrips.insert(index) } else { openStrips.remove(index) }
            setOpacity(on ? 1 : 0, of: strips[index], over: 0.18)
        }
    }

    /// Fades the whole view out and rests its films, or brings it back empty, ready for a
    /// film to fade in from its first frame.
    func setAside(_ hidden: Bool, over seconds: CFTimeInterval) {
        showing += 1
        let number = showing
        forgetWatch()
        current = nil
        arriving = false
        guard hidden else {
            aside = nil
            layer.removeAllAnimations()
            rest()
            alpha = 1
            return
        }
        if aside == nil { aside = (CACurrentMediaTime(), seconds) }
        UIView.animate(withDuration: seconds, delay: 0, options: [.beginFromCurrentState, .curveEaseInOut]) {
            self.alpha = 0
        } completion: { [weak self] _ in
            // Unless it has been asked back, or for something else, in the meantime.
            guard let self, number == self.showing else { return }
            self.rest()
        }
    }

    /// Both screens dark and both films stopped where they are.
    private func rest() {
        resting = true
        fadeEnds = 0
        for (player, screen) in zip(players, screens) {
            player.pause()
            setOpacity(0, of: screen, over: 0)
        }
    }

    /// Holds the films where they are (the app left the screen), or carries on.
    func setPaused(_ paused: Bool) {
        guard self.paused != paused else { return }
        self.paused = paused
        if paused {
            players.forEach { $0.pause() }
            return
        }
        guard !resting else { return }
        // The newest film, and the one it is fading in over.
        let newest = players[arriving ? 1 - front : front]
        if let item = newest.currentItem, !item.duration.isNumeric || item.currentTime() < item.duration {
            newest.play()
        }
    }

    // MARK: What is on show

    /// The film on show, and while one fades into the next, both: how far each has played, and
    /// how much of it is seen.
    var shown: [BroadcastWeather.Film] {
        guard !resting else { return [] }
        let faded = Self.eased(1 - (fadeEnds - CACurrentMediaTime()) / max(fadeLasts, 0.001))
        return screens.indices.compactMap { i in
            let share = i == front ? faded : 1 - faded
            guard let clip = clips[i], screens[i].opacity > 0, share > 0 else { return nil }
            let seconds = FilmProbe.timed("player.currentTime") { players[i].currentTime().seconds }
            return BroadcastWeather.Film(clip: clip, seconds: seconds.isFinite ? seconds : 0, share: share)
        }
    }

    /// How much of the view is there: less while it fades aside, and nothing once it has.
    var presence: Double {
        guard let aside else { return 1 }
        return 1 - Self.eased((CACurrentMediaTime() - aside.began) / max(aside.lasts, 0.001))
    }

    /// The course of a fade that eases in and out.
    private static func eased(_ part: Double) -> Double {
        let x = min(1, max(0, part))
        return x * x * (3 - 2 * x)
    }

    /// Stops both players and lets go of their films. The view isn't used again.
    func stop() {
        showing += 1
        forgetWatch()
        if let endWatch { NotificationCenter.default.removeObserver(endWatch) }
        endWatch = nil
        current = nil
        onEnd = nil
        onStamp = nil
        for player in players {
            player.pause()
            player.replaceCurrentItem(with: nil)
        }
    }
}

/// A figure's film view inside SwiftUI.
struct BroadcastFilm: UIViewRepresentable {
    let view: BroadcastFilmView

    func makeUIView(context: Context) -> BroadcastFilmView { view }
    func updateUIView(_ view: BroadcastFilmView, context: Context) {}
}
