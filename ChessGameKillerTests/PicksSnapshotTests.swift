import ChessKit
import SwiftUI
import UIKit
import XCTest
@testable import ChessGameKiller

/// TEMPORARY, for the audit: the screens the owner's choices change, drawn before a pick.
@MainActor
final class PicksSnapshotTests: XCTestCase {
    private let theme = BoardTheme.named(.gilded)
    private let defaults = UserDefaults.standard
    private static let small = CGSize(width: 375, height: 667)

    override func setUp() async throws {
        try await super.setUp()
        defaults.set(true, forKey: "coachVoiceMuted")
        defaults.set(BoardTheme.ID.gilded.rawValue, forKey: "boardTheme")
        defaults.set(true, forKey: "auditTrial")
    }

    override func tearDown() async throws {
        Premium.shared.pose(premium: nil)
        defaults.removeObject(forKey: "auditTrial")
        defaults.removeObject(forKey: Premium.activeKey)
        try await super.tearDown()
    }

    func testPremium() throws {
        Premium.shared.pose(premium: false)
        defaults.set(false, forKey: Premium.activeKey)
        let sizes: [(String, DynamicTypeSize)] = [("normal", .large), ("xxxl", .xxxLarge), ("ax1", .accessibility1),
                                                  ("ax3", .accessibility3), ("ax5", .accessibility5)]
        for (name, size) in sizes {
            try picture(PremiumOfferView(feature: nil).dynamicTypeSize(size), "picks-1-premium-\(name)")
            try picture(PremiumOfferView(feature: nil).dynamicTypeSize(size), "picks-1-premium-small-\(name)", size: Self.small)
        }
    }

    private func tapMove(_ match: MatchController, _ move: String) {
        match.tap(Square(String(move.prefix(2))))
        match.tap(Square(String(move.suffix(2))))
    }

    private func picture(_ view: some View, _ name: String, size: CGSize? = nil) throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = size.map { CGRect(origin: .zero, size: $0) } ?? scene.coordinateSpace.bounds
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        RunLoop.main.run(until: Date().addingTimeInterval(2))
        window.layoutIfNeeded()
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        window.isHidden = true
        let dir = try XCTUnwrap(ProcessInfo.processInfo.environment["SNAPSHOT_DIR"])
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }
}
