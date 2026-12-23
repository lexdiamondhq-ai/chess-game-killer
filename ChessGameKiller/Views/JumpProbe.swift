#if DEBUG
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// TEMPORARY, never merged: writes down what happens on the Settings page and when, to learn why
/// one tap on a jump button went nowhere.
enum JumpProbe {
    static let path = "/tmp/jumpprobe.log"
    private static let queue = DispatchQueue(label: "jumpprobe")

    static func log(_ line: String) {
        let now: Double = Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 10_000)
        let text: String = String(format: "%.2f ", now) + line + "\n"
        queue.async {
            let bytes = Array(text.utf8)
            let file = open(path, O_WRONLY | O_APPEND | O_CREAT, 0o666)
            guard file >= 0 else { return }
            _ = write(file, bytes, bytes.count)
            close(file)
        }
    }

    static func hang() {
        log("the page changes and the app hangs")
        Thread.sleep(forTimeInterval: 0.7)
    }

    /// Says when the main thread could not answer for more than a quarter of a second.
    static func watchMain() {
        Thread.detachNewThread {
            while true {
                let asked = Date()
                let answered = DispatchSemaphore(value: 0)
                DispatchQueue.main.async { answered.signal() }
                answered.wait()
                let late = Date().timeIntervalSince(asked)
                if late > 0.25 { log(String(format: "main was busy %.2f", late)) }
                Thread.sleep(forTimeInterval: 0.05)
            }
        }
    }
}

/// Jumps by itself while the page still glides from a flick, as a finger that flicks and then taps.
struct JumpProbeGlide: ViewModifier {
    let jump: () -> Void
    @State private var done = false

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollPhaseChange { _, phase in
                JumpProbe.log("phase \(phase)")
                guard phase == .decelerating, !done, UserDefaults.standard.bool(forKey: "probeGlide") else { return }
                done = true
                Task {
                    try? await Task.sleep(for: .seconds(0.15))
                    jump()
                }
            }
        } else {
            content
        }
    }
}

/// Notes when the sheet has landed, and every touch its window gets.
struct JumpProbeLanding: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> JumpProbeController { JumpProbeController() }
    func updateUIViewController(_ controller: JumpProbeController, context: Context) {}
}

final class JumpProbeController: UIViewController, UIGestureRecognizerDelegate {
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        JumpProbe.log("will appear")
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        JumpProbe.log("did appear")
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard let window = view.window else { return }
        if (window.gestureRecognizers ?? []).contains(where: { $0 is JumpProbeTouches }) { return }
        let touches = JumpProbeTouches(target: nil, action: nil)
        touches.cancelsTouchesInView = false
        touches.delaysTouchesBegan = false
        touches.delaysTouchesEnded = false
        touches.delegate = self
        window.addGestureRecognizer(touches)
        JumpProbe.log("listening")
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}

final class JumpProbeTouches: UIGestureRecognizer {
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches {
            let at = touch.location(in: nil)
            let on: String = touch.view.map { String(describing: type(of: $0)) } ?? "nothing"
            JumpProbe.log("touch down \(Int(at.x)),\(Int(at.y)) on \(on.prefix(60))")
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        JumpProbe.log("touch up")
        state = .failed
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        JumpProbe.log("touch cancelled")
        state = .failed
    }
}
#endif
