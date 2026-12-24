import AVFoundation
import UIKit

/// TEMPORARY, never merged: writes down what the films and the weather do, for the look at the real
/// screen. To /tmp/tour/probe.txt on the Mac, with the day's seconds in front.
@MainActor
enum FilmProbe {
    private static let path = "/tmp/tour/probe.txt"

    static func note(_ words: String) {
        let now = Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 86400)
        let line = String(format: "%.2f ", now) + words + "\n"
        guard let file = FileHandle(forWritingAtPath: path) else {
            try? line.write(toFile: path, atomically: false, encoding: .utf8)
            return
        }
        file.seekToEndOfFile()
        file.write(Data(line.utf8))
        try? file.close()
    }

    static func state(_ player: AVPlayer, _ screen: AVPlayerLayer) -> String {
        let item = player.currentItem
        return "status \(item?.status.rawValue ?? -1) time \(String(format: "%.3f", item?.currentTime().seconds ?? -1)) rate \(player.rate)"
            + " control \(player.timeControlStatus.rawValue) \(player.reasonForWaitingToPlay?.rawValue ?? "-")"
            + " ready \(screen.isReadyForDisplay) opacity \(screen.opacity)"
            + (item?.error.map { " ERROR \($0)" } ?? "")
    }

    // The painter's pace, once a second.
    private static var ticks = 0, drawn = 0, lay = 0.0, layMost = 0.0, draw = 0.0, drawMost = 0.0, gap = 0.0, last = 0.0, said = 0.0
    static func tick() {
        let now = CACurrentMediaTime()
        if last > 0 { gap = max(gap, now - last) }
        last = now
        ticks += 1
    }
    static func drew(lay a: Double, draw b: Double) {
        drawn += 1; lay += a; layMost = max(layMost, a); draw += b; drawMost = max(drawMost, b)
    }
    static func pace(_ films: BroadcastWeather.Films, _ weather: BroadcastWeather) {
        let now = CACurrentMediaTime()
        guard now - said >= 1 else { return }
        let over = now - said
        said = now
        let shown = films.players.map { player in
            player.showing.map { "\($0.name)@\(Int($0.frame)):\(String(format: "%.2f", $0.share))" }.joined(separator: "+") + "(\(String(format: "%.2f", player.presence)))"
        }.joined(separator: " | ")
        note(String(format: "PACE %.0f ticks %.0f drawn a second, lay %.1f most %.1f ms, draw %.1f most %.1f ms, longest gap %.0f ms, ours %.2f %.2f gust %.2f ",
                    Double(ticks) / over, Double(drawn) / over, lay / Double(max(1, drawn)) * 1000, layMost * 1000,
                    draw / Double(max(1, drawn)) * 1000, drawMost * 1000, gap * 1000, weather.ours.left, weather.ours.right, weather.gust) + shown)
        ticks = 0; drawn = 0; lay = 0; layMost = 0; draw = 0; drawMost = 0; gap = 0
    }
}
