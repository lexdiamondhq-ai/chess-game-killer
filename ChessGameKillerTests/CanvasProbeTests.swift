import SwiftUI
import UIKit
import XCTest
@testable import ChessGameKiller

/// TEMPORARY: when does a canvas stop drawing after "the app went to the background" was said?
@MainActor
final class CanvasProbeTests: XCTestCase {
    private func look(_ label: String) throws {
        let plain = AnyView(Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white))
        }.background(Color.black))
        let opening = AnyView(GildedKnightOpening(frozenAt: 3.1))
        let values = try [plain, opening].map { try brightness(of: $0) }
        NSLog("AUDIT PROBE %@: plain %.4f opening %.4f state %d", label, values[0], values[1],
              UIApplication.shared.applicationState.rawValue)
    }

    private func brightness(of view: AnyView) throws -> Double {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        window.isHidden = true
        guard let cg = image.cgImage else { return -1 }
        var bytes = [UInt8](repeating: 0, count: 64 * 128)
        guard let context = CGContext(data: &bytes, width: 64, height: 128, bitsPerComponent: 8, bytesPerRow: 64,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) else { return -2 }
        context.draw(cg, in: CGRect(x: 0, y: 0, width: 64, height: 128))
        return bytes.reduce(0) { $0 + Double($1) } / Double(bytes.count) / 255
    }

    private func pause(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

    func testProbe() throws {
        try look("at the start")
        pause(12)
        try look("12 s in")
        for object in [nil, UIApplication.shared] as [UIApplication?] {
            let name = object == nil ? "to nobody" : "to the app"
            NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: object)
            try look("background said \(name), at once")
            for seconds in [3.0, 7, 10, 20] {
                pause(seconds)
                try look("background said \(name), \(seconds) s more")
            }
            NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: object)
            try look("foreground said \(name)")
            NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: object)
            try look("active said \(name)")
        }
    }
}
