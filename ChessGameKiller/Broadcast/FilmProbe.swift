import AVFoundation
import UIKit

/// TEMPORARY, never merged: writes down what the films and the weather do, for the look at the real
/// screen. To /tmp/tour/probe.txt on the Mac, with the day's seconds in front.
@MainActor
enum FilmProbe {
    nonisolated private static let path = "/tmp/tour/probe.txt"
    nonisolated private static let desk = NSLock()

    nonisolated static func note(_ words: String) {
        desk.lock()
        defer { desk.unlock() }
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

    /// Says so when a call took longer than a quarter of a second.
    static func timed<T>(_ name: String, _ work: () -> T) -> T {
        let began = CACurrentMediaTime()
        let result = work()
        let took = CACurrentMediaTime() - began
        if took > 0.25 { note(String(format: "SLOW %@ took %.2f s", name, took)) }
        return result
    }

    private final class Pulse: @unchecked Sendable {
        private let lock = NSLock()
        private var answered = CACurrentMediaTime()
        func answer() { lock.lock(); answered = CACurrentMediaTime(); lock.unlock() }
        var last: CFTimeInterval { lock.lock(); defer { lock.unlock() }; return answered }
    }

    /// A thread of its own asks the main thread for an answer, four times a second. When none comes
    /// for a while, a file asks the Mac to write down what the main thread is doing (ios.yml).
    nonisolated static func listen() {
        guard FileManager.default.fileExists(atPath: "/tmp/tour") else { return }
        let pid = ProcessInfo.processInfo.processIdentifier
        note("LAUNCH pid \(pid) \(ProcessInfo.processInfo.arguments.dropFirst().joined(separator: " "))")
        let thread = Thread {
            let pulse = Pulse()
            let marks: [Double] = [2.5, 8, 20, 45]
            var asked = 0.0, said = 0, stalls = 0
            while true {
                Thread.sleep(forTimeInterval: 0.25)
                let now = CACurrentMediaTime()
                if pulse.last >= asked {
                    if said > 0 { note(String(format: "AWAKE stall %d after %.1f s", stalls, pulse.last - asked)) }
                    said = 0
                    asked = now
                    DispatchQueue.main.async { pulse.answer() }
                    continue
                }
                if said < marks.count, now - asked > marks[said] {
                    if said == 0 { stalls += 1 }
                    said += 1
                    note(String(format: "STILL stall %d for %.1f s", stalls, now - asked))
                    try? "\(pid)".write(toFile: "/tmp/tour/stall-\(pid)-\(String(format: "%03d", stalls))-\(said).ask", atomically: true, encoding: .utf8)
                }
            }
        }
        thread.name = "FilmProbe"
        thread.qualityOfService = .userInteractive
        thread.start()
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
