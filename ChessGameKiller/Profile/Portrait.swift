import PhotosUI
import SwiftUI
import UIKit

/// A picture from the Vault (Alex's pick A, 2026-12-10): art the app already has, so every phone
/// can draw it from its name alone. Friends are sent only this name, never a photo (play/PROTOCOL.md,
/// `portrait`), so there is nothing to check.
enum VaultPortrait: String, CaseIterable, Identifiable {
    // The four heroes painted for the King's hall.
    case wolf
    case dragonqueen
    case sellsword
    case shieldmaiden
    // The six piece sets of Settings > Pieces.
    case stone
    case porcelain
    case sovereign
    case jade
    case crystal
    case pearl

    var id: String { rawValue }

    var title: String {
        switch self {
        case .wolf: return "Wolf Knight"
        case .dragonqueen: return "Dragon Queen"
        case .sellsword: return "Sellsword"
        case .shieldmaiden: return "Shieldmaiden"
        case .stone: return "Stone"
        case .porcelain: return "Porcelain"
        case .sovereign: return "Sovereign"
        case .jade: return "Imperial Jade"
        case .crystal: return "Crystal"
        case .pearl: return "Black Pearl"
        }
    }

    var image: Image {
        switch self {
        case .wolf, .dragonqueen, .sellsword, .shieldmaiden: return Image("Portraits/\(rawValue)")
        case .stone: return PieceSet.stone.preview
        case .porcelain: return PieceSet.porcelain.preview
        case .sovereign: return PieceSet.sovereign.preview
        case .jade: return PieceSet.jade.preview
        case .crystal: return PieceSet.crystal.preview
        case .pearl: return PieceSet.blackPearl.preview
        }
    }

    /// A name from a friend's phone, or nil for anything this app doesn't have.
    init?(server: String?) {
        guard let server, let portrait = VaultPortrait(rawValue: server) else { return nil }
        self = portrait
    }
}

/// The player's own portrait: a Vault picture, their own photo (kept on this phone only), or none.
@MainActor
final class PortraitStore: ObservableObject {
    static let shared = PortraitStore()

    enum Choice: Equatable {
        case vault(VaultPortrait)
        case photo
    }

    static let storageKey = "portraitChoice"

    @Published private(set) var choice: Choice?
    @Published private(set) var photo: UIImage?

    private let defaults: UserDefaults
    private let photoURL: URL

    init(defaults: UserDefaults = .standard, folder: URL? = nil) {
        self.defaults = defaults
        let base = folder ?? (FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory)
        photoURL = base.appending(path: "portrait.jpg")
        let saved = defaults.string(forKey: Self.storageKey)
        if saved == "photo", let data = try? Data(contentsOf: photoURL), let image = UIImage(data: data) {
            choice = .photo
            photo = image
        } else if let saved, saved.hasPrefix("vault:"), let portrait = VaultPortrait(rawValue: String(saved.dropFirst(6))) {
            choice = .vault(portrait)
        }
    }

    /// The image to draw for the player, or nil to keep the old king or initial.
    var image: Image? {
        switch choice {
        case .vault(let portrait): return portrait.image
        case .photo: return photo.map { Image(uiImage: $0) }
        case nil: return nil
        }
    }

    /// What friends are sent: a Vault picture's name. A photo stays here, and friends see the initial.
    var serverName: String? {
        if case .vault(let portrait) = choice { return portrait.rawValue }
        return nil
    }

    /// Read from any thread by the game server's requests.
    nonisolated static func savedServerName(_ defaults: UserDefaults = .standard) -> String? {
        guard let saved = defaults.string(forKey: storageKey), saved.hasPrefix("vault:") else { return nil }
        return VaultPortrait(rawValue: String(saved.dropFirst(6)))?.rawValue
    }

    func pick(_ portrait: VaultPortrait) {
        choice = .vault(portrait)
        defaults.set("vault:\(portrait.rawValue)", forKey: Self.storageKey)
    }

    /// Keeps the photo small and square, on this phone only.
    func pick(photoData data: Data) -> Bool {
        guard let source = UIImage(data: data), let square = Self.square(source, side: 512),
              let jpeg = square.jpegData(compressionQuality: 0.85) else { return false }
        do {
            try FileManager.default.createDirectory(at: photoURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try jpeg.write(to: photoURL, options: [.atomic, .completeFileProtection])
        } catch {
            return false
        }
        photo = square
        choice = .photo
        defaults.set("photo", forKey: Self.storageKey)
        return true
    }

    func clear() {
        choice = nil
        photo = nil
        defaults.removeObject(forKey: Self.storageKey)
        try? FileManager.default.removeItem(at: photoURL)
    }

    /// The middle square of a picture, `side` points across.
    static func square(_ image: UIImage, side: CGFloat) -> UIImage? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = side / min(size.width, size.height)
        let drawn = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            image.draw(in: CGRect(x: (side - drawn.width) / 2, y: (side - drawn.height) / 2, width: drawn.width, height: drawn.height))
        }
    }
}

/// A portrait in a round coin with a thin gold rim, the size of the rival coins beside it.
struct PortraitCoin: View {
    let image: Image
    let size: CGFloat
    var rim = true

    var body: some View {
        image
            .resizable()
            .interpolation(.high)
            .scaledToFill()
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay {
                if rim {
                    Circle().strokeBorder(
                        LinearGradient(colors: [Polish.goldCatch(dark: false), Polish.goldBase(dark: false), Polish.goldDeep(dark: false)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: max(1, size * 0.035))
                }
            }
            .shadow(color: .black.opacity(0.28), radius: size * 0.05, y: size * 0.03)
            .accessibilityHidden(true)
    }
}

/// The player's own coin: their portrait, or `fallback` (the king, an initial) when there is none.
struct MyPortraitCoin<Fallback: View>: View {
    let size: CGFloat
    @ViewBuilder let fallback: () -> Fallback
    @ObservedObject private var store = PortraitStore.shared

    init(size: CGFloat, @ViewBuilder fallback: @escaping () -> Fallback) {
        self.size = size
        self.fallback = fallback
    }

    var body: some View {
        if let image = store.image {
            PortraitCoin(image: image, size: size)
        } else {
            fallback()
        }
    }
}

/// Pick your portrait: your own photo, or one from the Vault. It opens on the page it came from
/// (`tone`): that page's backdrop and inks, where it used to be the system's plain sheet with
/// one bright gold that was lost on cream.
struct PortraitPicker: View {
    /// The page it opens from. Nil keeps the system's plain page.
    var tone: HomeTone? = nil

    @ObservedObject private var store = PortraitStore.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var photoItem: PhotosPickerItem?
    @State private var photoFailed = false

    private var dark: Bool { (tone?.scheme ?? scheme) == .dark }
    /// Gold words: the deep ink on cream, the bright gold on a dark page.
    private var gold: Color { Polish.goldInk(dark: dark) }
    /// Gold rings and dashes: the solid gold, which stays gold in a thin line.
    private var rim: Color { Polish.goldFill(dark: dark) }
    private var quiet: Color { tone?.ink2 ?? Color.quietInk }
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    current
                        .frame(maxWidth: .infinity)
                        .padding(.top, 6)
                    Text("THE VAULT")
                        .font(.custom("Cinzel-Bold", size: 14))
                        .tracking(2)
                        .foregroundStyle(gold)
                    LazyVGrid(columns: columns, spacing: 14) {
                        photoTile
                        ForEach(VaultPortrait.allCases) { portrait in
                            Button {
                                store.pick(portrait)
                            } label: {
                                tile(PortraitCoin(image: portrait.image, size: 72, rim: false),
                                     on: store.choice == .vault(portrait))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(portrait.title)
                            .accessibilityAddTraits(store.choice == .vault(portrait) ? .isSelected : [])
                        }
                    }
                    Text(footnote)
                        .font(.app(.footnote))
                        .foregroundStyle(quiet)
                        .fixedSize(horizontal: false, vertical: true)
                    if store.choice != nil {
                        // The app's ruby, as "Cancel challenge" wears, in place of the system's red.
                        Button("Remove portrait") { store.clear() }
                            .buttonStyle(.plain)
                            .font(.app(.subheadline, weight: .semibold))
                            .foregroundStyle(ChallengeColors.danger)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 4)
                    }
                }
                .padding(20)
            }
            .background {
                if let tone {
                    HomeBackdrop(tone: tone, wash: false)
                }
            }
            .navigationTitle("Your portrait")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .tint(gold)
                }
            }
        }
        .presentationDetents([.large])
        // The page's own light or dark, title and all, as the page it came from wears.
        .environment(\.colorScheme, tone?.scheme ?? scheme)
        .preferredColorScheme(tone?.scheme)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                photoFailed = !(data.map { store.pick(photoData: $0) } ?? false)
                photoItem = nil
            }
        }
        .alert("That photo couldn't be used", isPresented: $photoFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Try another photo.")
        }
    }

    private var current: some View {
        VStack(spacing: 8) {
            if let image = store.image {
                PortraitCoin(image: image, size: 112)
            } else {
                Circle()
                    .fill(Color.primary.opacity(0.06))
                    .frame(width: 112, height: 112)
                    .overlay(Image(systemName: "person.fill").font(.system(size: 44)).foregroundStyle(quiet))
                    .overlay(Circle().strokeBorder(rim.opacity(0.5), lineWidth: 1))
            }
            Text(currentTitle)
                .font(.app(.subheadline, weight: .semibold))
                .foregroundStyle(quiet)
        }
        .accessibilityElement(children: .combine)
    }

    private var currentTitle: String {
        switch store.choice {
        case .vault(let portrait): return portrait.title
        case .photo: return "Your photo"
        case nil: return "No portrait yet"
        }
    }

    private var footnote: String {
        "Friends you play see your Vault portrait. Your own photo stays on this phone: friends see your initial instead."
    }

    private var photoTile: some View {
        PhotosPicker(selection: $photoItem, matching: .images, photoLibrary: .shared()) {
            tile(Group {
                if let photo = store.photo {
                    PortraitCoin(image: Image(uiImage: photo), size: 72, rim: false)
                } else {
                    Circle()
                        .strokeBorder(rim.opacity(0.8), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        .frame(width: 72, height: 72)
                        .overlay {
                            VStack(spacing: 2) {
                                Image(systemName: "plus")
                                    .font(.system(size: 16, weight: .semibold))
                                Text("My photo")
                                    .font(.app(size: 11, weight: .semibold))
                            }
                            .foregroundStyle(gold)
                        }
                }
            }, on: store.choice == .photo)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(store.photo == nil ? "Use my own photo" : "Change my photo")
    }

    private func tile(_ content: some View, on: Bool) -> some View {
        content
            .frame(width: 72, height: 72)
            .padding(3)
            .overlay {
                Circle().strokeBorder(on ? rim : Color.clear, lineWidth: 2.5)
            }
            .shadow(color: on ? rim.opacity(0.5) : .clear, radius: 6)
            .frame(maxWidth: .infinity)
            .contentShape(Circle())
    }
}
