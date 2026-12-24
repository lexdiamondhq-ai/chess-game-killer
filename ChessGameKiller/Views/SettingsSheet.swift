import ChessKit
import SwiftUI

/// Settings: the board's look with a live preview, how much the coach says,
/// sound and haptics, and the credits. Every choice is remembered.
struct SettingsSheet: View {
    @AppStorage("boardTheme") private var themeID: BoardTheme.ID = .gilded
    @AppStorage("showBestMoves") private var showBestMoves = false
    @AppStorage("showSecondBest") private var showSecondBest = true
    @AppStorage("coachVerdicts") private var showVerdicts = true
    @AppStorage("soundEffects") private var soundOn = true
    @AppStorage("haptics") private var hapticsOn = true
    /// Home's music. Its switch moved here from Home's header (Alex, 2026-11-07).
    @State private var homeMusic = HomeMusic.shared
    @State private var rivalTheme = RivalTheme.shared
    @AppStorage("rivalBanter") private var banterOn = true
    @AppStorage("sculpted3D") private var sculpted3D = true
    @AppStorage(BoardTilt.storageKey) private var tilt = BoardTilt.tilted
    @AppStorage(PieceSet.storageKey) private var pieceSet = PieceSet.stone
    @AppStorage(Heirloom.settingKey) private var heirloomOn = true
    @AppStorage(BoardTheme.coordinatesKey) private var coordinatesOn = true
    /// Online, friend and daily games: a move waits for its ✓ on the gold Play bar. Read by OnlineGame.
    @AppStorage(OnlineGame.confirmMovesKey) private var confirmMovesOn = true
    @AppStorage(HomeToneMode.key) private var homeTone = HomeToneMode.defaultMode
    @AppStorage(HomeSky.key) private var livingSky = true
    /// Shared with the lessons' speaker button and the highlight reel.
    @AppStorage("coachVoiceMuted") private var voiceMuted = false
    /// Out loud with the ring switch on silent. Read by CoachVoice when a lesson, reel or Leo's reply starts.
    @AppStorage(CoachVoice.speaksOnSilentKey) private var speaksOnSilent = false
    /// "Nice move", "Try again" and the like in puzzles and drills. Read by CoachReactions.
    @AppStorage(CoachReactions.storageKey) private var reactionsOn = true
    @AppStorage(ReviewLevel.storageKey) private var reviewLevel = ReviewLevel.club.rawValue
    /// One reminder a day, at the hour you usually play, only on a day not done yet.
    @AppStorage(DailyReminders.enabledKey) private var remindersOn = true
    @Environment(\.scenePhase) private var scenePhase
    @State private var remindersAllowed = true

    /// On only when reminders can really come: wanted here, and allowed by iOS.
    private var reminderSwitch: Binding<Bool> {
        Binding(get: { remindersOn && remindersAllowed }, set: { on in
            remindersOn = on
            guard on else { return }
            Task { @MainActor in
                if await DailyReminders.isAuthorized() {
                    remindersAllowed = true
                } else if await DailyReminders.canAsk() {
                    remindersAllowed = await DailyReminders.requestPermission()
                } else if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                    // Refused before: iOS never asks twice, so its own page is the only way.
                    openURL(url)
                }
            }
        })
    }

    private enum PremiumSheet: Identifiable {
        case general
        case feature(PremiumFeature)

        var id: String {
            switch self {
            case .general: return "general"
            case .feature(let feature): return feature.id
            }
        }

        var feature: PremiumFeature? {
            switch self {
            case .general: return nil
            case .feature(let feature): return feature
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @State private var premiumSheet: PremiumSheet?
    /// The game server's side of the player (username, friends, rating): Delete my account clears it.
    /// Nil in previews, and then the row is hidden.
    @Environment(ChallengeCenter.self) private var challenges: ChallengeCenter?
    @State private var confirmingDelete = false
    @State private var isDeleting = false
    /// What Delete my account answered: done, or why not.
    @State private var deleteNote: String?
    @Environment(\.openURL) private var openURL
    /// Nothing on this phone takes mail: Write to us shows the address to copy.
    @State private var hasNoMail = false

    // The jump buttons under the title (Alex's pick A, 2026-12-22: "Same page, same order. Tap a
    // name and you are there").
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The parts whose title has come up to the title bar.
    @State private var reached: Set<SettingsPart> = []
    @State private var atEnd = false
    /// The page has started to run under the title bar.
    @State private var runsUnder = false
    /// The part just asked for by its button, until the page has ridden there.
    @State private var asked: SettingsPart?
    /// VoiceOver goes along, to the title of the part.
    @AccessibilityFocusState private var heard: SettingsPart?

    private var here: SettingsPart { asked ?? .onScreen(reached: reached, atEnd: atEnd) }

    private var theme: BoardTheme { .named(themeID) }
    private var accent: Color { theme.trainingAccent }

    var body: some View {
        NavigationStack {
            ScrollViewReader { page in
                ScrollView {
                    parts
                        // The top of the page: Look leads here.
                        .id(SettingsPart.look)
                        .onGeometryChange(for: Bool.self) { $0.frame(in: .named(Self.pageSpace)).minY < -1 } action: { runsUnder = $0 }
                        .onGeometryChange(for: Bool.self) { proxy in
                            (proxy.bounds(of: .named(Self.pageSpace))?.maxY ?? 0) > proxy.size.height - 8
                        } action: { atEnd = $0 }
                }
                .coordinateSpace(.named(Self.pageSpace))
                .onFinger { asked = nil }
                .navigationTitle("Settings")
                .navigationBarTitleDisplayMode(.inline)
                .sheetTitleBar("Settings")
                .sheetBarRow(runsUnder: runsUnder) {
                    SettingsJumps(here: here, theme: theme) { jump(to: $0, on: page) }
                }
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                            .fontWeight(.semibold)
                    }
                }
            }
        }
        .presentationDetents([.large])
        .presentationBackground {
            TrainingBackdrop(theme: theme)
        }
        .sheet(item: $premiumSheet) { sheet in
            PremiumOfferView(feature: sheet.feature)
        }
        .tint(accent)
        .screenScheme(theme)
        .task(id: scenePhase) { remindersAllowed = await DailyReminders.isAuthorized() }
    }

    // MARK: The page

    private static let pageSpace = "settings"

    /// Takes the page to a part. Its button turns gold at once and stays so on the way, or the
    /// gold would run through every button in between.
    private func jump(to part: SettingsPart, on page: ScrollViewProxy) {
        asked = part
        ride(to: part, on: page)
        Task {
            try? await Task.sleep(for: .seconds(0.8))
            // A page that still glides from a flick can shake the ride off (seen in one of twelve
            // on the simulator), so it goes again until it is there.
            for _ in 0..<Self.moreRides where asked == part && SettingsPart.onScreen(reached: reached, atEnd: atEnd) != part {
                ride(to: part, on: page)
                try? await Task.sleep(for: .seconds(0.8))
            }
            guard asked == part else { return }
            asked = nil
            heard = part
        }
    }

    private func ride(to part: SettingsPart, on page: ScrollViewProxy) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.45)) { page.scrollTo(part, anchor: .top) }
    }

    /// None before iOS 18: it can't tell when a finger has taken the page somewhere else since
    /// (`onFinger`), and a second ride would pull the page away from under it.
    private static let moreRides: Int = {
        if #available(iOS 18.0, *) { return 2 }
        return 0
    }()

    /// Every setting, from top to bottom. The jump buttons under the title follow this order
    /// (`SettingsPart`).
    private var parts: some View {
        VStack(alignment: .leading, spacing: 22) {
            preview

            PremiumSettingsCard(theme: theme) { premiumSheet = .general }

            // Your portrait lives here now, not in the You panel, which had too much in it
            // (Alex, 2026-12-13).
            section("Portrait") {
                SettingsGroup(theme: theme) {
                    PortraitSettingsRow(theme: theme)
                }
            }

            // Light or dark lives here, not on the Today screen (Alex, 2026-11-07). The app
            // icon sat with it; it has its own section lower down now (Alex, 2026-11-09).
            section("Appearance") {
                SettingsGroup(theme: theme) {
                    PickerRow(title: "Light or dark", subtitle: homeTone.blurb, symbol: "circle.lefthalf.filled", theme: theme) {
                        Picker("Light or dark", selection: $homeTone) {
                            ForEach(HomeToneMode.allCases) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                    }
                    rule
                    // Home's light follows the day (Alex picked it, 2026-11-29).
                    ToggleRow(title: "Sky keeps time", subtitle: "Home's soft light follows your day: warm at dawn, gold at noon, rose at dusk, deep blue with a few stars at night. Off keeps the evening light.",
                              symbol: "sun.horizon", isOn: $livingSky, theme: theme)
                }
            }

            // The sets made for the tilted board, in tiles like the app icons (Alex,
            // 2026-11-09), under Light or dark and above the boards (Alex, 2026-11-10), so
            // the preview at the top is in sight as it changes into the one picked. On a
            // look that plays flat the tiles stay in place, dimmed, so picking a board
            // never moves the boards under the finger.
            section("Pieces", part: .pieces) {
                SettingsGroup(theme: theme) {
                    PieceSetPicker(selection: $pieceSet, board: theme.sculptedLook ?? .gilded, accent: theme.trainingFill)
                }
                .opacity(theme.sculptedLook == nil ? 0.4 : 1)
                .disabled(theme.sculptedLook == nil)
                if theme.sculptedLook == nil {
                    Text("\(theme.name) plays flat. Pick a 3D board, like Gilded, to choose its pieces.")
                        .font(.app(.footnote))
                        .foregroundStyle(.quiet)
                        .padding(.horizontal, 4)
                }
            }

            section("Board", part: .board) {
                // The rival boards (Spark to Singularity) are no longer offered here
                // (Alex, 2026-11-08: "Remove the rival options").
                themeGrid(Self.looks)
                SettingsGroup(theme: theme) {
                    // The "3D pieces" switch is gone (Alex, 2026-11-09: retire the old flat
                    // board). A look with a 3D board always plays on it, Tilted or Flat;
                    // SculptedSetting.settle() puts anyone who turned it off back.
                    if theme.sculptedLook != nil {
                        PickerRow(title: "Board view", subtitle: tilt.blurb, symbol: "cube.fill", theme: theme) {
                            Picker("Board view", selection: $tilt) {
                                ForEach(BoardTilt.allCases) { choice in
                                    Text(choice.title).tag(choice)
                                }
                            }
                        }
                        rule
                    }
                    ToggleRow(title: "Coordinates", subtitle: "The letters and numbers along the board's edge. Off hides them.",
                              symbol: "textformat.abc", isOn: $coordinatesOn, theme: theme)
                    rule
                    ToggleRow(title: "Piece history", subtitle: "Your pieces wear what they've been through: gold seams, a promoted pawn's collar, notches, patina.",
                              symbol: "seal.fill", isOn: $heirloomOn, theme: theme)
                    rule
                    ToggleRow(title: "Confirm moves", subtitle: "In online, friend and daily games (not Blitz or Bullet) your move waits on the board with a gold Play bar: tap ✓ to play it, ✕ to take it back. Off plays it the moment you tap.",
                              symbol: "checkmark.circle.fill", isOn: $confirmMovesOn, theme: theme)
                    // The switches for the earlier homes are gone (Alex, 2026-11-08): the
                    // app has one home. HomeLayouts.settle() puts anyone who turned them off back.
                }
            }

            section("Coach", part: .coach) {
                CoachPicker(theme: theme)
                    .padding(.bottom, 4)
                SettingsGroup(theme: theme) {
                    ToggleRow(title: "Move hints", subtitle: "Spotlights the coach's best move and says it under the board. Off for a fair game.",
                              symbol: "sparkles", isOn: $showBestMoves, theme: theme)
                    rule
                    ToggleRow(title: "Runner-up in the coach", subtitle: "The coach panel lists a second choice too. The board only ever lights the best.",
                              symbol: "lightbulb.fill", isOn: $showSecondBest, theme: theme)
                        .disabled(!showBestMoves)
                    rule
                    ToggleRow(title: "Move grades", subtitle: "Rates each move you play, from Best to Blunder.",
                              symbol: "star.fill", isOn: $showVerdicts, theme: theme)
                    rule
                    PickerRow(title: "Game review", subtitle: (ReviewLevel(rawValue: reviewLevel) ?? .club).blurb,
                              symbol: "backward.circle.fill", theme: theme) {
                        Picker("Game review", selection: $reviewLevel) {
                            ForEach(ReviewLevel.allCases) { level in
                                Text(level.title).tag(level.rawValue)
                            }
                        }
                    }
                    // The coach's voice, with the coach (Alex, 2026-11-08), not under Sound & feel.
                    rule
                    ToggleRow(title: "Coach's voice", subtitle: "\(Coach.current.name) reads lessons and highlight reels aloud. Captions always show.",
                              symbol: "waveform", isOn: Binding(get: { !voiceMuted }, set: { voiceMuted = !$0 }), theme: theme)
                    rule
                    ToggleRow(title: "Speak on silent", subtitle: "Lessons, reels and Talk It Through play out loud even with the ring switch on silent. Off, the coach goes quiet with it, like the game's sounds.",
                              symbol: "bell.slash.fill", isOn: $speaksOnSilent, theme: theme)
                        .disabled(voiceMuted)
                    rule
                    ToggleRow(title: "Voice reactions", subtitle: reactionsSubtitle,
                              symbol: "bubble.left.and.text.bubble.right.fill", isOn: $reactionsOn, theme: theme)
                        .disabled(voiceMuted)
                }
            }

            // Moved down from Appearance, under Voice reactions (Alex, 2026-11-09).
            section("App icon", part: .icon) {
                SettingsGroup(theme: theme) {
                    AppIconPicker(accent: theme.trainingFill)
                }
            }

            section("Sound & feel", part: .sound) {
                SettingsGroup(theme: theme) {
                    ToggleRow(title: "Sound effects", symbol: "speaker.wave.2.fill", isOn: $soundOn, theme: theme)
                    rule
                    ToggleRow(title: "Haptics", symbol: "iphone.radiowaves.left.and.right", isOn: $hapticsOn, theme: theme)
                    rule
                    if homeMusic.available {
                        ToggleRow(title: "Home music", symbol: "music.note", isOn: Binding(
                            get: { homeMusic.on },
                            set: { on in if on != homeMusic.on { homeMusic.toggle() } }
                        ), theme: theme)
                        rule
                    }
                    ToggleRow(title: "Rival themes", subtitle: "Each rival's score, quietly, under every game against it.",
                              symbol: "music.quarternote.3", isOn: Binding(
                        get: { rivalTheme.on },
                        set: { on in if on != rivalTheme.on { rivalTheme.toggle() } }
                    ), theme: theme)
                    rule
                    ToggleRow(title: "Daily reminder", subtitle: "At most one a day, around when you usually play, and only if the day isn't done yet.",
                              symbol: "flame.fill", isOn: reminderSwitch, theme: theme)
                    rule
                    ToggleRow(title: "Rival banter", subtitle: "Rivals talk to you during the game.",
                              symbol: "bubble.left.fill", isOn: $banterOn, theme: theme)
                }
            }

            section("About", part: .about) {
                SettingsGroup(theme: theme) {
                    // Every gesture and every rule that costs something, in plain words.
                    NavigationLink {
                        GuideView(theme: theme) {
                            Welcome.reset()
                            dismiss()
                        }
                    } label: {
                        LinkRowLabel(title: "How it works", symbol: "questionmark.circle.fill", theme: theme)
                    }
                    .buttonStyle(.plain)
                    rule
                    // Our address was only in the help of the Analyze page (Alex's pick, 2026-12-22).
                    Button(action: writeToUs) {
                        LinkRowLabel(title: "Write to us", subtitle: Self.address, symbol: "envelope.fill", theme: theme)
                    }
                    .buttonStyle(.plain)
                    .alert("Write to us", isPresented: $hasNoMail) {
                        Button("Copy the address") { UIPasteboard.general.string = Self.address }
                        Button("Close", role: .cancel) {}
                    } message: {
                        Text("This phone has no mail app set up. You can write to \(Self.address) from anywhere.")
                    }
                    rule
                    Link(destination: PremiumStyle.privacy) {
                        LinkRowLabel(title: "Privacy policy", symbol: "hand.raised.fill", theme: theme)
                    }
                    .buttonStyle(.plain)
                    rule
                    Link(destination: PremiumStyle.terms) {
                        LinkRowLabel(title: "Terms of use", symbol: "doc.text.fill", theme: theme)
                    }
                    .buttonStyle(.plain)
                    rule
                    // Delete my account (App Store guideline 5.1.1(v)): the username, friends,
                    // rating and alerts kept on the game server, deleted from inside the app.
                    if let challenges {
                        Button {
                            confirmingDelete = true
                        } label: {
                            LinkRowLabel(title: isDeleting ? "Deleting…" : "Delete my account",
                                         symbol: "person.crop.circle.badge.minus", theme: theme)
                        }
                        .buttonStyle(.plain)
                        .disabled(isDeleting)
                        .confirmationDialog("Delete your account?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                            Button("Delete my account", role: .destructive) {
                                isDeleting = true
                                Task {
                                    let problem = await challenges.friends.deleteAccount()
                                    isDeleting = false
                                    deleteNote = problem ?? Self.deletedNote
                                }
                            }
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text("Your @username, friends, online rating, challenges and game alerts are deleted from our server for good. Online games you already played keep the name you used until they expire, 30 days after they end. Your progress on this phone and your Premium plan stay.")
                        }
                        .alert("Delete my account", isPresented: Binding(get: { deleteNote != nil },
                                                                         set: { shown in if !shown { deleteNote = nil } })) {
                            Button("OK", role: .cancel) {}
                        } message: {
                            Text(deleteNote ?? "")
                        }
                        rule
                    }
                    // The licenses must stay in the app (Stockfish and the cburnett pieces are GPL,
                    // ChessKit is MIT), but not as a row of their own: tapping Version opens them
                    // (Alex picked B, 2026-11-24). The GPL's offer of the source lives at the foot
                    // of that page, not as a Settings row (Alex picked A, 2026-12-15).
                    NavigationLink {
                        LicensesView(theme: theme)
                    } label: {
                        HStack(spacing: 12) {
                            IconTile(symbol: "info.circle.fill", theme: theme)
                            Text("Version")
                                .font(.app(.body, weight: .semibold))
                                .foregroundStyle(Color.primary)
                            Spacer(minLength: 0)
                            Text(Self.version)
                                .font(.app(.subheadline).monospacedDigit())
                                .foregroundStyle(.quiet)
                            Image(systemName: "chevron.right")
                                .font(.app(.footnote, weight: .semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityHint("Opens the open-source licenses")
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 24)
        .animation(.easeInOut(duration: 0.35), value: themeID)
    }

    private static let deletedNote = "Your account is deleted. If you play online again, you start fresh as a new player."

    // MARK: Pieces of the screen

    /// The chosen board with a piece tapped, its moves and hints as they look in a game, as a
    /// close-up strip: the board as wide as the card, only the near rows in view, fading into the
    /// glass above (Alex picked C, 2026-12-12: "not a fan of the small board here").
    private var preview: some View {
        let threeD = theme.sculptedLook != nil && sculpted3D
        // Width over height of the whole board, as the Board view row below sets it.
        let aspect = threeD ? tilt.framing.aspect : 1
        // How much of the board's height the strip shows: the king's rows and the pieces in front.
        let shown: CGFloat = 0.4
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return Color.clear
            .aspectRatio(aspect / shown, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay {
                GeometryReader { geo in
                    let width = geo.size.width
                    BoardPreview(theme: theme, showBest: showBestMoves, size: width / aspect,
                                 threeD: threeD, pieceSet: pieceSet)
                        .frame(width: width, height: width / aspect)
                        .frame(width: width, height: geo.size.height, alignment: .bottom)
                }
                .mask {
                    LinearGradient(stops: [.init(color: .clear, location: 0),
                                           .init(color: .black, location: 0.42)],
                                   startPoint: .top, endPoint: .bottom)
                }
            }
            .background(SettingsCard(theme: theme, selected: false, color: accent))
            .clipShape(shape)
            .overlay { shape.strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5) }
            .animation(.snappy(duration: 0.3), value: tilt)
    }

    private var reactionsSubtitle: String {
        "Now and then in puzzles and drills, \(Coach.current.name) says \"Nice move\", \"Try again\" or \"Brilliant!\""
    }

    private var rule: some View {
        // A hairline that stops short of the gilded edge, as Home's rows do.
        Rectangle()
            .fill(Color.primary.opacity(0.14))
            .frame(height: 0.5)
            .padding(.leading, 60)
            .padding(.trailing, 14)
    }

    /// Every look that is not a rival's own board, in the menu's order.
    private static let looks = BoardTheme.all.filter { look in !BoardTheme.rivals.contains { $0.id == look.id } }

    private func themeGrid(_ options: [BoardTheme]) -> some View {
        // Two to a row, or one in very big letters, where half a row cut every name.
        let columns: Int = typeSize.isAccessibilitySize ? 1 : 2
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: columns), spacing: 12) {
            ForEach(options) { option in
                let open: Bool = RivalBoardsEarned.opens(option)
                ThemeCard(option: option, isSelected: option.id == themeID, theme: theme, locked: !open,
                          earnedBy: open ? nil : Self.earnedBy(option)) {
                    if open {
                        withAnimation(.easeInOut(duration: 0.35)) { themeID = option.id }
                    } else {
                        premiumSheet = .feature(.boardLooks)
                    }
                }
            }
        }
    }

    /// The crowd whose defeat opens a rival board, like "The 1000s". Nil for any other look.
    private static func earnedBy(_ look: BoardTheme) -> String? {
        guard let index = BoardTheme.rivals.firstIndex(where: { $0.id == look.id }),
              let level = MatchController.Level(rawValue: index) else { return nil }
        return level.rival.name.midSentence
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: title)
                .padding(.horizontal, 2)
            content()
        }
    }

    /// A section with a jump button of its own.
    private func section<Content: View>(_ title: String, part: SettingsPart, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: title)
                .padding(.horizontal, 2)
                .accessibilityFocused($heard, equals: part)
            content()
        }
        // Said once as it goes by, not at every step of a scroll.
        .onGeometryChange(for: Bool.self) { $0.frame(in: .named(Self.pageSpace)).minY < SettingsPart.line } action: { up in
            if up { reached.insert(part) } else { reached.remove(part) }
        }
        // A jump leaves a little air over the title.
        .padding(.top, 14)
        .id(part)
        .padding(.top, -14)
    }

    /// Where a person writes to us: the address on the website's support page.
    static let address = "beautyofchessapp@gmail.com"

    /// A new mail to us with the version in its subject, the first thing we would ask.
    static var mail: URL? {
        var mail = URLComponents()
        mail.scheme = "mailto"
        mail.path = address
        mail.queryItems = [URLQueryItem(name: "subject", value: "Beauty of Chess \(version)")]
        return mail.url
    }

    private func writeToUs() {
        guard let mail = Self.mail else { return }
        openURL(mail) { opened in hasNoMail = !opened }
    }

    /// "0.1.0 (1)" from the bundle.
    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "0"
        let build = info?["CFBundleVersion"] as? String ?? "0"
        return "\(short) (\(build))"
    }
}

private extension View {
    /// Says when a finger moves the page. Goes on the scroll view; silent before iOS 18.
    @ViewBuilder
    func onFinger(_ action: @escaping () -> Void) -> some View {
        if #available(iOS 18.0, *) {
            onScrollPhaseChange { _, phase in
                if phase == .interacting { action() }
            }
        } else {
            self
        }
    }
}

// MARK: - The jump buttons

/// The parts of Settings that have a button under the title, in the page's own order. Look is
/// the top of the page: the board, Premium, your portrait, light or dark.
enum SettingsPart: String, CaseIterable {
    case look, pieces, board, coach, icon, sound, about

    /// One short word, so the row reads at a glance.
    var title: String { rawValue.capitalized }

    /// How far under the title bar a part's title may be when the part counts as the one in
    /// sight. Less than the shortest part is tall, or a jump there would light the next button.
    static let line: CGFloat = 110

    /// The part in sight: the last whose title has come up to the bar. The last part of all is
    /// too short to get there, so it has its turn when the page can go no further.
    static func onScreen(reached: Set<SettingsPart>, atEnd: Bool) -> SettingsPart {
        if atEnd { return .about }
        return allCases.last { reached.contains($0) } ?? .look
    }
}

/// The row of buttons under Settings' title, one for each part of the page. The gold one says
/// where you are, and the row slides along to keep it in sight.
private struct SettingsJumps: View {
    let here: SettingsPart
    let theme: BoardTheme
    let jump: (SettingsPart) -> Void

    var body: some View {
        ScrollViewReader { row in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    // Known by their words: the parts themselves are the ids of the page's
                    // sections, and a jump must find those and not a button.
                    ForEach(SettingsPart.allCases, id: \.title) { part in
                        button(part)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, 8)
            }
            .scrollIndicators(.hidden)
            // The gold's glow falls below the row.
            .scrollClipDisabled()
            .onChange(of: here) { _, part in
                withAnimation(.snappy(duration: 0.3)) { row.scrollTo(part.title, anchor: .center) }
            }
        }
        .animation(.snappy(duration: 0.25), value: here)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Parts of Settings")
    }

    private func button(_ part: SettingsPart) -> some View {
        let isOn: Bool = part == here
        let gilded: Bool = theme.screenTone != nil
        return Button { jump(part) } label: {
            Text(part.title)
                .font(.app(.subheadline, weight: .semibold))
                .foregroundStyle(isOn ? Polish.pillInk(gilded: gilded) : AnyShapeStyle(Color.primary))
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(minHeight: 34)
                .background {
                    if isOn {
                        MainPillFill(gilded: gilded, plain: theme.trainingAccent)
                    } else {
                        GlassSurface(shape: Capsule())
                    }
                }
                .contentShape(TapRoom(x: 4, y: 5))
        }
        .buttonStyle(HomeStagePress())
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityHint("Goes to that part of the page")
    }
}

// MARK: - The live preview

/// A small board that is not for playing: it shows a theme the way a game draws it,
/// with the king tapped and its moves dotted. With hints on, castling, the coach's pick,
/// is in the spotlight.
struct BoardPreview: View {
    let theme: BoardTheme
    let showBest: Bool
    var size: CGFloat = 160
    /// The look's real 3D board, with the same position and marks.
    var threeD = false
    /// The pieces that board wears.
    var pieceSet = PieceSet.stone

    @AppStorage(BoardTheme.coordinatesKey) private var showsCoordinates = true
    @AppStorage(BoardTilt.storageKey) private var tilt = BoardTilt.tilted

    private static let position = Position(fen: "r1bqk2r/ppp2ppp/2np1n2/2b1p3/2B1P3/2NP1N2/PPP2PPP/R1BQK2R w KQkq - 0 6")
    private static let best = (from: Square.e1, to: Square.g1)
    /// The tapped king and where it can go.
    private static let selected = Square.e1
    private static let targets: Set<Square> = [.d2, .e2, .f1, .g1]

    var body: some View {
        if threeD, SculptedAssets.shared.isLoaded, let position = Self.position {
            // As tall as the flat preview, and as wide as the angled board needs.
            // Tilted or Flat, as the Board view row below sets it.
            SculptedStillBoard(position: position, look: pieceSet.dress(theme.sculptedLook ?? .gilded), hints: stillHints,
                               selected: Self.selected, targets: Self.targets, framing: tilt.framing)
                .frame(width: size * tilt.framing.aspect, height: size)
                .animation(.snappy(duration: 0.3), value: tilt)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(pieceSet == .stone ? "Preview of the \(theme.name) board"
                                    : "Preview of the \(theme.name) board with the \(pieceSet.title) pieces")
        } else {
            flatPreview
        }
    }

    private var stillHints: [SculptedHint] {
        showBest ? [SculptedHint(from: Self.best.from, to: Self.best.to, isBest: true)] : []
    }

    @ViewBuilder
    private var flatPreview: some View {
        let inset = theme.frameInset(side: size, coordinates: showsCoordinates)
        let sq = (size - inset * 2) / 8
        let corner = RoundedRectangle(cornerRadius: sq * 0.12, style: .continuous)
        ZStack(alignment: .topLeading) {
            ZStack {
                if let art = theme.boardArt {
                    BoardArt(name: art, flipped: false, coordinates: showsCoordinates)
                }
                if let surface = theme.surface {
                    LinearGradient(colors: surface, startPoint: .topLeading, endPoint: .bottomTrailing)
                }
                squares(size: sq)
                    .padding(inset)
            }
            .frame(width: size, height: size)
            .clipShape(corner)
            // Only the picture is clipped, so a king on the far rank may rise above the frame.
            ZStack(alignment: .topLeading) {
                ForEach(Self.position?.pieces ?? [], id: \.square) { piece in
                    PieceImage(piece: piece, theme: theme, size: sq, onBoard: true)
                        .position(center(of: piece.square, size: sq))
                        // Nearer rows in front, and left to right within a row, so overlaps never flicker.
                        .zIndex(Double((7 - piece.square.rankIndex) * 8 + piece.square.fileIndex))
                }
            }
            .frame(width: sq * 8, height: sq * 8)
            .padding(inset)
        }
        .frame(width: size, height: size)
        .overlay {
            if let edge = theme.boardEdge {
                corner.strokeBorder(edge, lineWidth: 1)
            }
        }
        .background {
            ForEach(Array(theme.boardShadows.enumerated()), id: \.offset) { index, color in
                corner.fill(color)
                    .blur(radius: sq * (theme.isDark ? 0.3 + 0.35 * CGFloat(index) : 0.25))
                    .offset(y: theme.isDark ? 0 : sq * 0.08)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: showBest)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of the \(theme.name) board")
    }

    private func squares(size: CGFloat) -> some View {
        VStack(spacing: 0) {
            ForEach(0..<8, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<8, id: \.self) { column in
                        squareView(Square(file: column, rank: 7 - row), size: size)
                    }
                }
            }
        }
    }

    /// One square as the game draws it: the tapped king's square, the hint spotlight,
    /// and a dot (or a ring around a piece) where the king can go.
    private func squareView(_ square: Square, size: CGFloat) -> some View {
        let isLight = (square.fileIndex + square.rankIndex) % 2 == 1
        let isTarget = Self.targets.contains(square)
        return ZStack {
            Rectangle().fill(theme.squareFill(isLight: isLight))
            if let gridLine = theme.gridLine {
                Rectangle().strokeBorder(gridLine, lineWidth: 0.5)
            }
            let lit = square == Self.best.from || square == Self.best.to
            if showBest, !lit {
                Rectangle().fill(Color.black.opacity(HintSpotlight.dim))
            }
            if square == Self.selected {
                Rectangle().fill(theme.selected)
                if let ring = theme.selectedRing {
                    Rectangle().strokeBorder(ring, lineWidth: size * 0.035)
                }
            }
            if showBest, lit {
                SpotlightMark(size: size, isTarget: square == Self.best.to)
            }
            if isTarget {
                MoveDot(occupied: Self.position?.piece(at: square) != nil,
                        hint: showBest && square == Self.best.to ? true : nil,
                        color: theme.hint, glow: theme.hintGlow, size: size)
            }
        }
        .frame(width: size, height: size)
    }

    private func center(of square: Square, size: CGFloat) -> CGPoint {
        CGPoint(x: (CGFloat(square.fileIndex) + 0.5) * size, y: (CGFloat(7 - square.rankIndex) + 0.5) * size)
    }
}

// MARK: - Rows and cards

/// One board look: a four-square swatch, its name, and a check on the swatch when it is the current one.
private struct ThemeCard: View {
    let option: BoardTheme
    let isSelected: Bool
    /// The current theme, for the accent color.
    let theme: BoardTheme
    /// Premium's, or a rival's not yet beaten: a crown in place of the check.
    var locked = false
    /// For a rival board not yet won, the crowd that opens it: a lock and "Beat …" in place of the crown.
    var earnedBy: String? = nil
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            HStack(spacing: 12) {
                swatch
                    .overlay(alignment: .topTrailing) {
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 17, weight: .semibold))
                                .symbolRenderingMode(.palette)
                                // Espresso on gold, as on the gold buttons, and a ring cut from the card.
                                .foregroundStyle(Polish.onMetal, theme.trainingFill)
                                .background(Circle().fill(theme.screenIsDark ? Color.black : Color.white).padding(-1.5))
                                .offset(x: 7, y: -7)
                                .transition(.scale.combined(with: .opacity))
                        } else if earnedBy != nil || locked {
                            // The crown (Premium) or lock (a rival's board) sits on the swatch's
                            // corner, where the check goes, so the name has the tile's full width.
                            Image(systemName: earnedBy != nil ? "lock.fill" : "crown.fill")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(earnedBy != nil ? Color.secondary : theme.trainingAccent)
                                .frame(width: 19, height: 19)
                                .background(Circle().fill(theme.screenIsDark ? Color(white: 0.13) : Color.white))
                                .overlay(Circle().strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5))
                                .offset(x: 7, y: -7)
                                .accessibilityHidden(true)
                        }
                    }
                VStack(alignment: .leading, spacing: 1) {
                    Text(option.name)
                        .font(.display(.headline, weight: .semibold))
                        .foregroundStyle(locked ? Color.quiet : Color.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if let earnedBy {
                        Text("Beat \(earnedBy)")
                            .font(.app(.caption))
                            .foregroundStyle(.quiet)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 72)
            .background(SettingsCard(theme: theme, selected: isSelected, color: theme.trainingAccent))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .animation(.snappy, value: isSelected)
        .accessibilityLabel(earnedBy.map { "\(option.name) board, beat \($0) to open it" }
                            ?? (locked ? "\(option.name) board, Premium" : "\(option.name) board"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var swatch: some View {
        ZStack {
            if let art = option.boardArt {
                // The four centre squares, close enough to show the stone: the art is the whole
                // board with a frame 1/18 wide, so a square is 1/9 of it.
                Image(art).resizable().interpolation(.high).scaledToFill().scaleEffect(4.5)
            } else {
                if let surface = option.surface {
                    LinearGradient(colors: surface, startPoint: .topLeading, endPoint: .bottomTrailing)
                }
                checker
            }
        }
        .frame(width: 44, height: 44)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(option.boardEdge ?? (theme.screenIsDark ? Polish.goldBase(dark: true).opacity(0.38)
                                                                      : Color.black.opacity(0.1)),
                              lineWidth: theme.screenIsDark ? 0.75 : 1)
        }
        .shadow(color: option.backdrop != nil ? Polish.cast(dark: theme.screenIsDark, strength: 1.75)
                    : option.isDark ? Color(hex: 0x3CDCE6).opacity(0.35) : .black.opacity(0.1),
                radius: 5, y: option.backdrop != nil ? 2 : 0)
        .accessibilityHidden(true)
    }

    private var checker: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Rectangle().fill(option.light)
                Rectangle().fill(option.dark)
            }
            HStack(spacing: 0) {
                Rectangle().fill(option.dark)
                Rectangle().fill(option.light)
            }
        }
    }
}

/// A switch with an icon tile and an optional line under the title.
private struct ToggleRow: View {
    let title: String
    var subtitle: String?
    let symbol: String
    @Binding var isOn: Bool
    let theme: BoardTheme

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(spacing: 12) {
                IconTile(symbol: symbol, theme: theme)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.app(.body, weight: .semibold))
                    if let subtitle {
                        Text(subtitle)
                            .font(.app(.caption))
                            .foregroundStyle(.quiet)
                    }
                }
            }
            .opacity(isEnabled ? 1 : 0.4)
        }
        .tint(theme.trainingFill)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

/// Your portrait: a Vault picture or your own photo (Alex's pick A, 2026-12-10), picked on a page
/// over Settings.
private struct PortraitSettingsRow: View {
    let theme: BoardTheme

    @ObservedObject private var portraits = PortraitStore.shared
    @State private var picking = false

    private var line: String {
        switch portraits.choice {
        case .vault(let portrait): return portrait.title
        case .photo: return "Your photo"
        case nil: return "Your own photo, or one from the Vault"
        }
    }

    var body: some View {
        Button { picking = true } label: {
            HStack(spacing: 12) {
                Group {
                    if let image = portraits.image {
                        PortraitCoin(image: image, size: 34)
                    } else {
                        IconTile(symbol: "person.crop.circle", theme: theme)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Portrait")
                        .font(.app(.body, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(line)
                        .font(.app(.caption))
                        .foregroundStyle(.quiet)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward")
                    .font(.app(.footnote, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Pick a picture from the Vault or your own photo")
        .sheet(isPresented: $picking) { PortraitPicker() }
    }
}

/// A choice with an icon tile, a line under the title, and a menu of options on the right.
private struct PickerRow<Choice: View>: View {
    let title: String
    var subtitle: String?
    let symbol: String
    let theme: BoardTheme
    @ViewBuilder let choice: Choice
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // With very big letters the menu goes under the words: beside them it broke its own
        // value in two ("Mid-dle").
        let big: Bool = typeSize.isAccessibilitySize
        let layout = big ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 12))
        HStack(spacing: 12) {
            IconTile(symbol: symbol, theme: theme)
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.app(.body, weight: .semibold))
                    if let subtitle {
                        Text(subtitle)
                            .font(.app(.caption))
                            .foregroundStyle(.quiet)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                choice
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .tint(theme.trainingAccent)
                    // Air between the words and the menu; under them it starts where they do, a
                    // menu's own padding taken back.
                    .padding(.leading, big ? -12 : 20)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

/// A row that leads somewhere: icon tile, title, chevron, and an optional line under the title.
private struct LinkRowLabel: View {
    let title: String
    var subtitle: String?
    let symbol: String
    let theme: BoardTheme

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: symbol, theme: theme)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.app(.body, weight: .semibold))
                    .foregroundStyle(Color.primary)
                if let subtitle {
                    Text(subtitle)
                        .font(.app(.caption))
                        .foregroundStyle(.quiet)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.app(.footnote, weight: .semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, subtitle == nil ? 12 : 10)
        .contentShape(Rectangle())
    }
}

/// A rounded square with a symbol in the accent color.
private struct IconTile: View {
    let symbol: String
    let theme: BoardTheme

    var body: some View {
        let accent = theme.trainingAccent
        let tile = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Image(systemName: symbol)
            // One strength for the whole glyph: the Haptics phone's waves are drawn faint otherwise.
            .symbolRenderingMode(.monochrome)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(accent)
            .frame(width: 34, height: 34)
            .background {
                // Lit from above with a fine rim, as the Learn rows' plates are.
                tile.fill(LinearGradient(colors: [accent.opacity(0.24), accent.opacity(0.1)],
                                         startPoint: .top, endPoint: .bottom))
            }
            .overlay {
                tile.strokeBorder(LinearGradient(colors: [accent.opacity(0.5), accent.opacity(0.2)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
            }
            .accessibilityHidden(true)
    }
}

/// Rows stacked in one card.
private struct SettingsGroup<Content: View>: View {
    let theme: BoardTheme
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .background(SettingsCard(theme: theme, selected: false, color: theme.trainingAccent))
    }
}

/// The app's glass, outlined in color when selected.
private struct SettingsCard: View {
    let theme: BoardTheme
    let selected: Bool
    let color: Color

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        GlassSurface(shape: shape)
            .overlay {
                if selected {
                    shape.strokeBorder(color, lineWidth: 1.5)
                        .shadow(color: color.opacity(theme.glows ? 0.45 : 0.2), radius: theme.glows ? 10 : 6)
                }
            }
    }
}

/// The backdrop for a sheet, in the theme's colors. The game screen stands on it too.
struct SheetBackdrop: View {
    let theme: BoardTheme

    var body: some View {
        ThemeBackdrop(theme: theme)
    }
}

// MARK: - Licenses

/// What the app is built on, and the terms each part comes with.
struct LicensesView: View {
    let theme: BoardTheme

    private struct Credit: Identifiable {
        let name: String
        let license: String
        let detail: String
        let url: URL

        var id: String { name }
    }

    private static let credits: [Credit] = [
        Credit(name: "Stockfish 17", license: "GPL v3",
               detail: "The engine behind every rival and the coach, running on your phone.",
               url: URL(string: "https://stockfishchess.org")!),
        Credit(name: "ChessKit", license: "MIT",
               detail: "The rules of chess: legal moves, check, checkmate and notation.",
               url: URL(string: "https://github.com/chesskit-app/chesskit-swift")!),
        Credit(name: "ChessKitEngine", license: "MIT",
               detail: "Runs Stockfish inside the app.",
               url: URL(string: "https://github.com/chesskit-app/chesskit-engine")!),
        Credit(name: "cburnett pieces", license: "GPL v2 or later",
               detail: "Piece artwork by Colin M.L. Burnett, via Lichess. The Neon set is recolored from it.",
               url: URL(string: "https://github.com/lichess-org/lila/tree/master/public/piece/cburnett")!),
        Credit(name: "Lichess puzzle database", license: "CC0",
               detail: "The puzzles and Puzzle Rush: positions from real games, rated by Lichess players.",
               url: URL(string: "https://database.lichess.org/#puzzles")!),
        Credit(name: "Piece sounds", license: "Pixabay License",
               detail: "The wooden moves, captures and castling: a real recording of chess pieces by simone_ds, from Pixabay under the Pixabay Content License.",
               url: URL(string: "https://pixabay.com/sound-effects/film-special-effects-chess-pieces-60890/")!),
        // The typefaces. Each one's OFL.txt ships beside its font files (Shared/Fonts, Home/Fonts, App/Fonts).
        Credit(name: "Geist", license: "SIL OFL 1.1",
               detail: "The app's typeface, by Vercel with Basement Studio. Copyright the Geist Project Authors.",
               url: URL(string: "https://github.com/vercel/geist-font")!),
        Credit(name: "Cinzel and Cinzel Decorative", license: "SIL OFL 1.1",
               detail: "The carved titles, by Natanael Gama. Copyright the Cinzel Project Authors.",
               url: URL(string: "https://github.com/NDISCOVER/Cinzel")!),
        Credit(name: "Cormorant Garamond", license: "SIL OFL 1.1",
               detail: "The opening's title, by Christian Thalmann. Copyright the Cormorant Project Authors.",
               url: URL(string: "https://github.com/CatharsisFonts/Cormorant")!),
    ]

    /// "ChessKit on GitHub", or the site's own name, such as "stockfishchess.org".
    private func linkTitle(_ credit: Credit) -> String {
        let host = credit.url.host ?? "Website"
        return host == "github.com" ? "\(credit.name) on GitHub" : host
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Beauty of Chess is built on open source, and is open source itself under the GPL because it ships with Stockfish.")
                    .font(.app(.footnote))
                    .foregroundStyle(.quiet)
                    .padding(.bottom, 4)
                ForEach(Self.credits) { credit in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(credit.name)
                                .font(.app(.headline))
                            Spacer(minLength: 8)
                            Text(credit.license)
                                .font(.app(.caption, weight: .semibold))
                                .foregroundStyle(theme.trainingAccent)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(theme.trainingAccent.opacity(0.14), in: Capsule())
                        }
                        Text(credit.detail)
                            .font(.app(.subheadline))
                            .foregroundStyle(.quiet)
                            .fixedSize(horizontal: false, vertical: true)
                        Link(destination: credit.url) {
                            Label(linkTitle(credit), systemImage: "arrow.up.right")
                                .font(.app(.caption, weight: .semibold))
                        }
                        .padding(.top, 2)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(SettingsCard(theme: theme, selected: false, color: theme.trainingAccent))
                    .accessibilityElement(children: .combine)
                }
                Link(destination: URL(string: "https://github.com/lexdiamondhq-ai/chess-game-killer")!) {
                    Label("Beauty of Chess source code", systemImage: "chevron.left.forwardslash.chevron.right")
                        .font(.app(.subheadline, weight: .semibold))
                }
                .padding(.top, 8)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .background(TrainingBackdrop(theme: theme))
        .navigationTitle("Licenses")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview("Neon") {
    SettingsSheet()
        .onAppear { UserDefaults.standard.set("neon", forKey: "boardTheme") }
}

#Preview("Fabergé") {
    SettingsSheet()
        .onAppear { UserDefaults.standard.set("faberge", forKey: "boardTheme") }
}
