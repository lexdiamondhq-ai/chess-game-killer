import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

/// The challenge's link as a QR code, dark on ivory, for a friend next to you to scan with their camera.
struct InviteQRCode: View {
    let url: URL
    /// On a light page the ivory plate takes a fine gold rim, or it melts into the cream card.
    var rimmed: Bool = false

    var body: some View {
        Group {
            if let image = Self.image(for: url.absoluteString) {
                Image(uiImage: image)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
            } else {
                Color.clear
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(hex: 0xF3EEE6)))
        .overlay {
            if rimmed {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Polish.goldBase(dark: false).opacity(0.45), lineWidth: 0.75)
            }
        }
    }

    /// The QR code at one point a module; the view scales it up without smoothing.
    static func image(for text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        // Dark modules in the page's near-black, the rest clear (the ivory card shows through).
        let colored = output.applyingFilter("CIFalseColor", parameters: [
            "inputColor0": CIColor(red: 0.106, green: 0.102, blue: 0.098, alpha: 1),
            "inputColor1": CIColor(red: 0, green: 0, blue: 0, alpha: 0),
        ])
        guard let cg = CIContext().createCGImage(colored, from: colored.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// Picking (or changing) the player's @username, so friends can find them.
struct UsernamePicker: View {
    let name: String
    let theme: BoardTheme

    @Environment(ChallengeCenter.self) private var center
    @Environment(\.dismiss) private var dismiss
    @State private var username = ""
    @State private var problem: String?
    @State private var saving = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text(center.friends.you == nil ? "Pick your username" : "Change your username")
                    .font(.display(size: 26, weight: .medium))
                Text("Friends find you by it and send you challenges. Letters, numbers, _ and . only.")
                    .font(theme.challengeFont(15))
                    .foregroundStyle(.quiet)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                Text("@")
                    .font(theme.challengeFont(19, .semibold))
                    .foregroundStyle(theme.challengeAccent)
                TextField("username", text: $username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.asciiCapable)
                    .submitLabel(.done)
                    .font(theme.challengeFont(19, .medium))
                    .focused($focused)
                    .onSubmit(save)
                    .onChange(of: username) { _, new in
                        let lowered = new.lowercased().replacingOccurrences(of: "@", with: "")
                        let trimmed = String(lowered.prefix(20))
                        if trimmed != new { username = trimmed }
                        problem = nil
                    }
            }
            .padding(.horizontal, 16)
            .frame(height: 54)
            .challengeGlass(RoundedRectangle(cornerRadius: 14, style: .continuous))
            if let problem {
                Text(problem)
                    .font(theme.challengeFont(13))
                    .foregroundStyle(ChallengeColors.danger)
                    .transition(.opacity)
            }
            Spacer(minLength: 0)
            Button(action: save) {
                ZStack {
                    Text("Save").opacity(saving ? 0 : 1)
                    if saving { ProgressView() }
                }
            }
            .buttonStyle(ChallengeButtonStyle(kind: .primary, theme: theme))
            .disabled(saving || username.count < 3)
        }
        .padding(.horizontal, 22)
        .padding(.top, 28)
        .padding(.bottom, 16)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .tint(theme.challengeAccent)
        .screenScheme(theme)
        .animation(.snappy(duration: 0.2), value: problem)
        .onAppear {
            username = center.friends.you?.username ?? FriendDirectory.suggestion(from: name)
            focused = true
        }
    }

    private func save() {
        guard !saving, username.count >= 3 else { return }
        saving = true
        Task {
            let why = await center.friends.claim(username, name: name.isEmpty ? username : name)
            saving = false
            if let why {
                problem = why
            } else {
                dismiss()
            }
        }
    }
}

/// A challenge a friend sent by username, floating at the top of the app: open it, or let it go.
struct FriendInviteBanner: View {
    let note: FriendInviteNote
    let theme: BoardTheme
    let open: () -> Void
    let close: () -> Void

    /// The line under the name: "challenges you · 10+0 · you play Black".
    static func subline(_ detail: String) -> String {
        detail.isEmpty ? "challenges you" : "challenges you · \(detail)"
    }

    /// The window it floats over: the game screen is dark whatever the home's tone.
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 12) {
            PersonAvatar(person: note.from, size: 40, theme: theme)
            VStack(alignment: .leading, spacing: 2) {
                // The name has the first line to itself and the sentence goes on under it, so a
                // long name no longer cuts "challenges you" short.
                Text(note.from.name)
                    .font(theme.challengeFont(15, .semibold))
                    .lineLimit(1)
                Text(Self.subline(note.detail))
                    .font(theme.challengeFont(13))
                    .foregroundStyle(.quiet)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 6)
            // The pill is the button's own label, so the whole gold shape takes the tap and not
            // only the word.
            Button(action: open) {
                Text("Play")
                    .font(theme.challengeFont(15, .semibold))
                    .foregroundStyle(theme.screenTone != nil ? Polish.onMetal : theme.onChallengeAccent)
                    .padding(.horizontal, 16)
                    .frame(height: 34)
                    .background { MainPillFill(gilded: theme.screenTone != nil, plain: theme.challengeAccent) }
                    .contentShape(TapRoom(y: 5))
            }
            .buttonStyle(ChallengePressStyle())
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .contentShape(TapRoom(x: 8, y: 8))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Not now")
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .padding(.vertical, 10)
        .background {
            let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
            ZStack {
                // The lift is drawn under the pane only, so nothing inside the glass casts its own.
                shape.fill(Polish.cast(dark: scheme == .dark, strength: 1.75))
                    .blur(radius: 12)
                    .offset(y: 8)
                    // A shadow takes no touches: the banner floats over the whole app.
                    .allowsHitTesting(false)
                shape.fill(.ultraThinMaterial)
            }
        }
        // A friend is asking: the bright edge.
        .overlay { PolishedEdge(shape: RoundedRectangle(cornerRadius: 22, style: .continuous), edge: .lit) }
        .padding(.horizontal, 14)
        .accessibilityElement(children: .contain)
    }
}

/// Where the game alert banner shows: the one up now, if any, sliding in from the top and leaving
/// by itself after a few seconds. Used over the app (ChallengeHost) and over Challenge a friend's own screens.
struct GameAlertBannerSlot: View {
    let theme: BoardTheme
    @Environment(ChallengeCenter.self) private var center: ChallengeCenter?
    @Environment(\.scenePhase) private var scenePhase

    /// How long a banner stays when it is neither opened nor closed.
    static let seconds: Double = 6

    var body: some View {
        if let center, let note = center.gameAlert {
            GameAlertBanner(note: note, theme: theme) {
                center.dismissGameAlert(note)
                center.open(code: note.code)
            } close: {
                center.dismissGameAlert(note)
            }
            .transition(.move(edge: .top).combined(with: .opacity))
            .id(note.id)
            .task(id: scenePhase) {
                // Its seconds are counted while somebody can see it.
                guard scenePhase == .active else { return }
                try? await Task.sleep(for: .seconds(Self.seconds))
                guard !Task.isCancelled else { return }
                center.dismissGameAlert(note)
            }
        }
    }
}

/// A word about one of the player's games while the app is open ("Maria moved"): a small gold
/// banner in the invite banner's glass. A tap anywhere on it opens the game.
struct GameAlertBanner: View {
    let note: GameAlertNote
    let theme: BoardTheme
    let open: () -> Void
    let close: () -> Void

    /// The window it floats over: the game screen is dark whatever the home's tone.
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 12) {
            // The whole pane opens the game; the cross beside it only puts the banner away.
            Button(action: open) {
                HStack(spacing: 12) {
                    Image(systemName: note.symbol)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(theme.screenTone != nil ? Polish.onMetal : theme.onChallengeAccent)
                        .frame(width: 34, height: 34)
                        .background { MainPillFill(gilded: theme.screenTone != nil, plain: theme.challengeAccent) }
                        .clipShape(Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(note.title)
                            .font(theme.challengeFont(15, .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        if !note.detail.isEmpty {
                            Text(note.detail)
                                .font(theme.challengeFont(13))
                                .foregroundStyle(.quiet)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 6)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(ChallengePressStyle())
            .accessibilityHint("Opens the game")
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .padding(.vertical, 9)
        .background {
            let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
            ZStack {
                shape.fill(Polish.cast(dark: scheme == .dark, strength: 1.75))
                    .blur(radius: 12)
                    .offset(y: 8)
                    .allowsHitTesting(false)
                shape.fill(.ultraThinMaterial)
            }
        }
        // News of a game: the bright edge, as on a friend's challenge.
        .overlay { PolishedEdge(shape: RoundedRectangle(cornerRadius: 22, style: .continuous), edge: .lit) }
        .padding(.horizontal, 14)
        .accessibilityElement(children: .contain)
    }
}
