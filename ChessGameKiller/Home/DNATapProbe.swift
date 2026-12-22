import QuartzCore
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// TEMP: writes down every touch, press and stall while the Chess DNA card is tapped by a robot.
enum DNATapProbe {
    static let name: String? = UserDefaults.standard.string(forKey: "dnaTapProbe")
    static let held = UserDefaults.standard.bool(forKey: "dnaHeld")
    static let gone = UserDefaults.standard.bool(forKey: "dnaGone")
    private static let queue = DispatchQueue(label: "dna.probe")
    private static var file: FileHandle?
    private static var watch: DispatchSourceTimer?
    private static var poses = 0
    private static var beats = 0
    private static var waiting = false

    static func note(_ words: String) {
        guard name != nil else { return }
        let at: CFTimeInterval = CACurrentMediaTime()
        queue.async { write(at, words) }
    }

    static func posed() {
        guard name != nil else { return }
        queue.async { poses += 1 }
    }

    private static func write(_ at: CFTimeInterval, _ words: String) {
        guard let name else { return }
        if file == nil {
            let path = "/tmp/dna-probe-\(name).log"
            FileManager.default.createFile(atPath: path, contents: nil)
            file = FileHandle(forWritingAtPath: path)
        }
        file?.write(Data((String(format: "%.3f ", at) + words + "\n").utf8))
    }

    static func start() {
        guard name != nil, watch == nil else { return }
        let window: UIWindow? = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        window?.addGestureRecognizer(TouchProbe.made())
        note("start, window \(window == nil ? "missing" : "found")")
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: .milliseconds(100))
        timer.setEventHandler {
            beats += 1
            if beats % 20 == 0 {
                write(CACurrentMediaTime(), "poses in 2 s: \(poses)")
                poses = 0
            }
            guard !waiting else { return }
            waiting = true
            let asked: CFTimeInterval = CACurrentMediaTime()
            DispatchQueue.main.async {
                let took: CFTimeInterval = CACurrentMediaTime() - asked
                queue.async {
                    waiting = false
                    if took > 0.2 { write(CACurrentMediaTime(), String(format: "main thread stood still %.2f", took)) }
                }
            }
        }
        watch = timer
        timer.resume()
    }
}

/// TEMP: sees every touch and takes none.
final class TouchProbe: UIGestureRecognizer, UIGestureRecognizerDelegate {
    private var moves = 0

    static func made() -> TouchProbe {
        let probe = TouchProbe(target: nil, action: nil)
        probe.cancelsTouchesInView = false
        probe.delaysTouchesBegan = false
        probe.delaysTouchesEnded = false
        probe.delegate = probe
        return probe
    }

    private func say(_ phase: String, _ touches: Set<UITouch>) {
        guard let touch = touches.first else { return }
        let spot: CGPoint = touch.location(in: nil)
        let late: CFTimeInterval = CACurrentMediaTime() - touch.timestamp
        DNATapProbe.note("touch \(phase) \(Int(spot.x)),\(Int(spot.y)) \(String(format: "%.3f", late)) late, on \(touch.view.map { String(describing: type(of: $0)).prefix(40) } ?? "nothing")")
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) { moves = 0; say("began", touches) }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) { moves += 1; if moves < 3 { say("moved", touches) } }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { say("ended", touches); state = .failed }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { say("CANCELLED", touches); state = .failed }
    func gestureRecognizer(_ a: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith b: UIGestureRecognizer) -> Bool { true }
}
