import Darwin
import XCTest

/// TEMPORARY, never merged: taps Coach as SettingsTapTests does, again and again, and prints what
/// the app wrote down about each ride.
final class JumpProbeTests: TapTestCase {
    private static let path = "/tmp/jumpprobe.log"

    func testRides1() { rides(4) }
    func testRides2() { rides(4) }
    func testRides3() { rides(4) }
    func testRides4() { rides(4) }
    func testRides5() { rides(4) }
    func testRides6() { rides(4) }
    /// The page changes and the app hangs for a moment while the page rides.
    func testRidesWithAStall1() { rides(4, ["-probeStall", "YES"]) }
    func testRidesWithAStall2() { rides(4, ["-probeStall", "YES"]) }

    private func rides(_ count: Int, _ arguments: [String] = []) {
        for ride in 1...count {
            try? FileManager.default.removeItem(atPath: Self.path)
            mark("T launch")
            launch(["-showcaseOpen", "settings"] + arguments)
            mark("T launched")
            expectPage("Settings", after: "Opening Settings")
            mark("T page seen")
            tap(buttons("Coach"), "The Coach button", scrolls: false)
            mark("T tapped")
            var arrived = false
            let deadline = Date().addingTimeInterval(12)
            repeat {
                let heading = texts("COACH").firstMatch
                if touchable(buttons("Coach"))?.isSelected == true, heading.exists,
                   heading.frame.midY > 0, heading.frame.midY < app.frame.height * 0.35 {
                    arrived = true
                    break
                }
                Thread.sleep(forTimeInterval: 0.4)
            } while Date() < deadline
            let heading = texts("COACH").firstMatch
            let at: String = heading.exists ? "\(Int(heading.frame.midY))" : "nowhere"
            mark(arrived ? "T arrived" : "T NOT ARRIVED, the title is at \(at)")
            let story = (try? String(contentsOfFile: Self.path, encoding: .utf8)) ?? "nothing written"
            print("TAPNOTE \(name) ride \(ride) \(arrived ? "arrived" : "LOST"): "
                  + story.replacingOccurrences(of: "\n", with: " | "))
        }
    }

    private func mark(_ line: String) {
        let now: Double = Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 10_000)
        let bytes = Array((String(format: "%.2f ", now) + line + "\n").utf8)
        let file = Darwin.open(Self.path, O_WRONLY | O_APPEND | O_CREAT, 0o666)
        guard file >= 0 else { return }
        _ = Darwin.write(file, bytes, bytes.count)
        Darwin.close(file)
    }
}
