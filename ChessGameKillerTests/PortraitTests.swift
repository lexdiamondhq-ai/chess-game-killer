import SwiftUI
import UIKit
import XCTest
@testable import ChessGameKiller

/// Your portrait (Alex's pick A, 2026-12-10): a Vault picture friends see by name, or your own
/// photo kept on this phone. Pictures saved to SNAPSHOT_DIR as portrait-*.png.
@MainActor
final class PortraitTests: XCTestCase {

    private var suite: UserDefaults!
    private var folder: URL!

    override func setUp() async throws {
        suite = UserDefaults(suiteName: "PortraitTests")
        suite.removePersistentDomain(forName: "PortraitTests")
        folder = FileManager.default.temporaryDirectory.appending(path: "PortraitTests-\(UUID().uuidString)")
    }

    override func tearDown() async throws {
        suite.removePersistentDomain(forName: "PortraitTests")
        try? FileManager.default.removeItem(at: folder)
    }

    func testEveryVaultPictureIsInTheApp() {
        for portrait in VaultPortrait.allCases {
            let name: String
            switch portrait {
            case .wolf, .dragonqueen, .sellsword, .shieldmaiden: name = "Portraits/\(portrait.rawValue)"
            case .pearl: name = "PieceSets/blackPearl"
            default: name = "PieceSets/\(portrait.rawValue)"
            }
            XCTAssertNotNil(UIImage(named: name), "\(portrait.rawValue) has no picture")
        }
    }

    /// The server keeps the same ten names (play/src/game.js PORTRAITS).
    func testTheVaultNamesMatchTheServer() {
        XCTAssertEqual(VaultPortrait.allCases.map(\.rawValue),
                       ["wolf", "dragonqueen", "sellsword", "shieldmaiden", "stone", "porcelain", "sovereign", "jade", "crystal", "pearl"])
        XCTAssertNil(VaultPortrait(server: "https://x.example/a.jpg"))
        XCTAssertNil(VaultPortrait(server: nil))
        XCTAssertEqual(VaultPortrait(server: "wolf"), .wolf)
    }

    func testAVaultPickIsKeptAndSentByName() {
        let store = PortraitStore(defaults: suite, folder: folder)
        XCTAssertNil(store.choice)
        XCTAssertNil(store.serverName)
        store.pick(.dragonqueen)
        XCTAssertEqual(store.serverName, "dragonqueen")
        XCTAssertEqual(PortraitStore.savedServerName(suite), "dragonqueen")
        let again = PortraitStore(defaults: suite, folder: folder)
        XCTAssertEqual(again.choice, .vault(.dragonqueen))
    }

    func testYourOwnPhotoStaysOnThePhone() throws {
        let store = PortraitStore(defaults: suite, folder: folder)
        store.pick(.wolf)
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 600)).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 900, height: 600))
        }
        XCTAssertTrue(store.pick(photoData: try XCTUnwrap(photo.jpegData(compressionQuality: 0.9))))
        XCTAssertEqual(store.choice, .photo)
        // Square and small, and never sent: friends see the initial.
        XCTAssertEqual(store.photo?.size, CGSize(width: 512, height: 512))
        XCTAssertNil(store.serverName)
        XCTAssertNil(PortraitStore.savedServerName(suite))
        let again = PortraitStore(defaults: suite, folder: folder)
        XCTAssertEqual(again.choice, .photo)
        XCTAssertNotNil(again.photo)
        again.clear()
        XCTAssertNil(PortraitStore(defaults: suite, folder: folder).choice)
        XCTAssertFalse(store.pick(photoData: Data("not a picture".utf8)))
    }

    func testAFriendsPortraitIsReadFromTheGame() throws {
        let json = #"{"name":"Maria","portrait":"shieldmaiden","seated":true}"#
        let player = try JSONDecoder().decode(FriendGameState.Player.self, from: Data(json.utf8))
        XCTAssertEqual(player.portrait, "shieldmaiden")
        let older = try JSONDecoder().decode(FriendGameState.Player.self, from: Data(#"{"name":"Sam","seated":true}"#.utf8))
        XCTAssertNil(older.portrait)
    }

    func testPictures() throws {
        let saved = UserDefaults.standard.string(forKey: PortraitStore.storageKey)
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: PortraitStore.storageKey) } else { PortraitStore.shared.clear() }
        }
        PortraitStore.shared.pick(.wolf)
        try snapshot("portrait-picker", view: Color.black.ignoresSafeArea().sheet(isPresented: .constant(true)) { PortraitPicker() })
        let theme = BoardTheme.named(.gilded)
        let row = HStack(spacing: 18) {
            VStack {
                MyPortraitCoin(size: 44) { Color.gray }
                Text("You").font(.caption)
            }
            Text("0 – 1").font(.custom("Cinzel-Bold", size: 42)).foregroundStyle(Color(hex: 0xE2B86F))
            VStack {
                RivalCoin(rival: Rival.all.last!, size: 44)
                Text("Rival").font(.caption)
            }
            ChallengeAvatar(name: "Maria", theme: theme, size: 40, online: true, crest: true, portrait: VaultPortrait.dragonqueen.image)
            ChallengeAvatar(name: "Sam", theme: theme, size: 40, online: false, crest: true)
        }
        .padding(30)
        .background(Color(hex: 0x24201B))
        try snapshot("portrait-coins", view: row.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black))
    }

    private func snapshot(_ name: String, view: some View, wait: TimeInterval = 2) throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        RunLoop.main.run(until: Date().addingTimeInterval(wait))
        window.layoutIfNeeded()
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], let data = image.pngData() {
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
        window.rootViewController?.presentedViewController?.dismiss(animated: false)
        window.isHidden = true
    }
}
