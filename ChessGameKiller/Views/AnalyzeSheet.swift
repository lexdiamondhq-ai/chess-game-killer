import ChessKit
import PhotosUI
import SwiftUI

/// The analyzer, where every Analyze button opens: start from a photo, a screenshot, an empty
/// board or the current game, then see Stockfish's two best moves and play them out.
struct AnalyzeSheet: View {
    let theme: BoardTheme
    /// The game on the board, if one has started.
    let currentFEN: String?
    let engine: ChessEngine?
    /// Who "Play from here" plays, and on what clock.
    let rival: String
    let clock: TimeControl
    /// The rival of a game that starting another would cost, so the person is asked first.
    let forfeits: String?
    /// Called when the person analyzes a game still being played: that counts as help, like Undo.
    let onAnalyzeGame: (() -> Void)?
    let onPlay: (PositionDraft) -> Void

    /// The app's one session, so the board is still there when Analyze opens again.
    @Bindable var session: ScanSession
    @State private var photoItem: PhotosPickerItem?
    @State private var isLoadingPhoto = false
    @State private var showingCamera = false
    /// Held until the camera cover finishes dismissing so a scan-limit sheet never collides with it.
    @State private var capturedPhoto: UIImage?
    /// Photo scans run out (3 a week free; Premium only meets a high fair-use guard): then the offer shows.
    @State private var offer: PremiumFeature?
    /// The AI notice before the first scan, and the picture waiting on its answer.
    @State private var aiNotice: AINotice?
    @State private var waitingPhoto: UIImage?
    @Environment(\.dismiss) private var dismiss
    /// The player's games, for the Your games row. Absent only in pictures that don't need it.
    @Environment(GameVault.self) private var vault: GameVault?

    init(
        theme: BoardTheme,
        currentFEN: String?,
        engine: ChessEngine?,
        session: ScanSession,
        rival: String,
        clock: TimeControl,
        forfeits: String? = nil,
        onAnalyzeGame: (() -> Void)? = nil,
        onPlay: @escaping (PositionDraft) -> Void
    ) {
        self.theme = theme
        self.currentFEN = currentFEN
        self.engine = engine
        self.rival = rival
        self.clock = clock
        self.forfeits = forfeits
        self.onAnalyzeGame = onAnalyzeGame
        self.onPlay = onPlay
        self.session = session
    }

    private var accent: Color { theme.homeMetalAccent }
    private var hasCamera: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }
    /// The game on the board when it has moves to look at (opened from Home there may be none).
    private var gameFEN: String? {
        guard let currentFEN,
              currentFEN.split(separator: " ").first != Position.standard.fen.split(separator: " ").first else { return nil }
        return currentFEN
    }

    private var canScan: Bool { Premium.shared.canUse(.scan) }

    /// The card's line, with the scans left when there's a limit.
    private func scanDetail(_ line: String) -> String {
        // Premium feels unlimited: no countdown, the fair-use guard only speaks if it's reached.
        if Premium.shared.isPremium, Premium.shared.canUse(.scan) { return line }
        guard let left = Premium.shared.remaining(.scan),
              let allowance = Premium.shared.allowance(.scan) else { return line }
        let when: String = allowance.period == .day ? "today" : "this week"
        return left == 0 ? "\(line). No scans left \(when)" : "\(line). \(left) left \(when)"
    }

    /// Reads a picture, if a scan is left; otherwise the offer.
    private func scan(_ image: UIImage) {
        guard Premium.shared.canUse(.scan) else {
            offer = .scan
            return
        }
        // The first scan asks before the picture leaves the phone (AINotice). Not now: it stays here.
        guard AINotice.scan.isAgreed() else {
            waitingPhoto = image
            aiNotice = .scan
            return
        }
        // Counted when the reader answers, not when the picture is sent: a scan lost to a bad
        // connection isn't taken from the week's few.
        session.read(image) { _ = Premium.shared.use(.scan) }
    }

    var body: some View {
        NavigationStack(path: $session.path) {
            ScrollView {
                VStack(spacing: 12) {
                    Text("Snap a real board, pick a screenshot or set one up. I'll find the best moves, and you can play them out.")
                        .font(.app(.subheadline))
                        .foregroundStyle(.quiet)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.bottom, 8)

                    // Opened from a game, the game comes first (Alex's pick 8A, screen review 2026-11-19).
                    if let gameFEN {
                        Button {
                            onAnalyzeGame?()
                            session.analyze(fen: gameFEN)
                        } label: {
                            StartCard(symbol: Glyphs.analyze, title: "This game",
                                      detail: onAnalyzeGame == nil
                                          ? "The position in your game right now"
                                          : "Your game as it stands. Counts as help, like Undo.",
                                      theme: theme)
                        }
                        .buttonStyle(.plain)
                    }
                    if hasCamera {
                        Button {
                            if canScan { showingCamera = true } else { offer = .scan }
                        } label: {
                            StartCard(symbol: "camera.fill", title: "Take a photo",
                                      detail: scanDetail("Point your camera at a real board"), theme: theme)
                        }
                        .buttonStyle(.plain)
                    }
                    if canScan {
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            StartCard(symbol: "photo.on.rectangle.angled", title: "Choose a photo",
                                      detail: scanDetail("A picture or a screenshot of a board"), theme: theme,
                                      isLoading: isLoadingPhoto)
                        }
                        .buttonStyle(.plain)
                        .disabled(isLoadingPhoto)
                    } else {
                        Button { offer = .scan } label: {
                            StartCard(symbol: "photo.on.rectangle.angled", title: "Choose a photo",
                                      detail: scanDetail("A picture or a screenshot of a board"), theme: theme)
                        }
                        .buttonStyle(.plain)
                    }
                    Button { session.setUpByHand() } label: {
                        StartCard(symbol: "square.grid.3x3.fill", title: "Set up position",
                                  detail: "Start from the opening position and change it", theme: theme)
                    }
                    .buttonStyle(.plain)
                    // Saved games first, then the rest, to step through move by move (Alex, 2026-11-29).
                    if vault != nil {
                        Button { session.showGames() } label: {
                            StartCard(symbol: "star.fill", title: "Your games",
                                      detail: "Games you saved, then your recent ones", theme: theme)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("analyzeYourGames")
                    }
                }
                .padding(20)
            }
            .navigationTitle("Analyze")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .navigationDestination(for: ScanSession.Step.self) { step in
                destination(step)
                    // A page pushed inside a sheet is plain white (black in the dark) on its own:
                    // it wears the first page's color, as its bottom bar already did.
                    .background { TrainingBackdrop(theme: theme, wash: false) }
            }
        }
        // Opens the line to the photo reader while a photo is picked or taken.
        .task { session.warmUpReader() }
        .onChange(of: showingCamera) { _, showing in
            if showing { session.warmUpReader() }
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            session.warmUpReader()
            Task {
                // Loading can mean an iCloud download, so show that something is happening.
                isLoadingPhoto = true
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    scan(image)
                } else {
                    session.failToLoadPhoto()
                }
                isLoadingPhoto = false
                photoItem = nil
            }
        }
        .fullScreenCover(isPresented: $showingCamera, onDismiss: {
            if let image = capturedPhoto {
                capturedPhoto = nil
                scan(image)
            }
        }) {
            CameraPicker { image in capturedPhoto = image }
                .ignoresSafeArea()
        }
        .premiumOffer($offer)
        .aiNotice($aiNotice) { _ in
            if let photo = waitingPhoto { scan(photo) }
            waitingPhoto = nil
        } declined: { _ in
            waitingPhoto = nil
        }
        .tint(accent)
        .presentationBackground {
            TrainingBackdrop(theme: theme, wash: false)
        }
        .screenScheme(theme)
    }
}

extension AnalyzeSheet {
    @ViewBuilder
    fileprivate func destination(_ step: ScanSession.Step) -> some View {
        switch step {
        case .reading:
            // The analysis board straight away, while the photo is read (Alex, 2026-11-13,
            // "Board right away"): its pieces and arrows come in when the reading lands.
            AnalysisView(draft: .empty, theme: theme, engine: nil, rival: rival, clock: clock,
                         photo: session.photo,
                         readingPhoto: true,
                         onStopReading: { withAnimation(.snappy) { session.stopReading() } },
                         onLeaveReading: { session.leaveReading() }) { _ in }
        case .editor:
            BoardEditorView(session: session, theme: theme)
        case .games:
            if let vault {
                AnalyzeGamesList(vault: vault, theme: theme) { game in
                    session.analyze(game: game)
                }
            }
        case .analysis:
            if let game = session.analyzedGame {
                // A saved game: its moves to step through, from the player's side of the board.
                AnalysisView(draft: session.analyzed, theme: theme, engine: engine, model: session.analysis,
                             rival: rival, clock: clock, forfeits: forfeits,
                             onSwitchTurn: { session.switchTurn(of: $0, flipped: $1) },
                             title: "vs \(game.opponentShown)", startFlipped: !game.playerIsWhite) { draft in
                    onPlay(draft)
                    dismiss()
                }
                .id(session.analysisRun)
            } else {
                // A photo's analysis can open the editor to fix a piece; coming back starts it over.
                AnalysisView(draft: session.analyzed, theme: theme, engine: engine, model: session.analysis,
                             rival: rival, clock: clock, forfeits: forfeits,
                             photo: session.photo, photoDoubts: session.photoDoubts,
                             onEditPieces: { session.editPieces($0) },
                             onSwitchTurn: { session.switchTurn(of: $0, flipped: $1) },
                             photoButtons: photoButtons, startFlipped: session.keptFlip) { draft in
                    onPlay(draft)
                    dismiss()
                }
                .id(session.analysisRun)
            }
        }
    }

    /// Take a photo and Upload a photo, lower right on the analysis, so a new board can come in
    /// from there without going back (Alex, 2026-11-08). Same scans and limit as the first screen.
    fileprivate var photoButtons: AnalysisPhotoButtons {
        AnalysisPhotoButtons(hasCamera: hasCamera, canScan: canScan, item: $photoItem,
                             isLoading: isLoadingPhoto) {
            if canScan { showingCamera = true } else { offer = .scan }
        } onNoScans: {
            offer = .scan
        }
    }
}

/// The analysis's two photo buttons: the camera, and a picture or screenshot from Photos.
/// Either one reads the new board and opens its analysis, as from the analyzer's first screen.
struct AnalysisPhotoButtons: View {
    let hasCamera: Bool
    let canScan: Bool
    @Binding var item: PhotosPickerItem?
    let isLoading: Bool
    let onCamera: () -> Void
    let onNoScans: () -> Void

    var body: some View {
        if hasCamera {
            Button(action: onCamera) {
                Label("Take a photo", systemImage: "camera")
            }
            .accessibilityHint("Snap a real board to analyze it")
        }
        if canScan {
            PhotosPicker(selection: $item, matching: .images) {
                Label("Choose a photo", systemImage: "photo.on.rectangle")
            }
            .disabled(isLoading)
            .accessibilityHint("A picture or a screenshot of a board, to analyze it")
        } else {
            Button(action: onNoScans) {
                Label("Choose a photo", systemImage: "photo.on.rectangle")
            }
        }
    }
}

/// The camera or photo button at the right of the slim bottom strip: a plain gold icon.
private struct PhotoPillStyle: ButtonStyle {
    let accent: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.app(.title3, weight: .semibold))
            .foregroundStyle(accent)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.55 : 1)
    }
}

/// A step button in the slim bottom strip: a plain gold icon, faded when there's nowhere to go.
private struct PlainStepStyle: ButtonStyle {
    let accent: Color
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(accent)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .opacity(isEnabled ? (configuration.isPressed ? 0.55 : 1) : 0.3)
    }
}

/// Play the line in the slim bottom strip: the one filled gold pill, so it reads as the main button.
/// The page's gold for words is a deep bronze on a light page, where black on it could hardly be
/// read, so the pill wears the same gold as every other main button.
private struct GoldPlayStyle: ButtonStyle {
    let theme: BoardTheme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let gilded: Bool = theme.screenTone != nil
        configuration.label
            .foregroundStyle(Polish.pillInk(gilded: gilded))
            .padding(.horizontal, 16)
            .frame(height: 38)
            .background { MainPillFill(gilded: gilded, plain: theme.homeMetalAccent) }
            .contentShape(Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
            .frame(maxWidth: .infinity)
    }
}

/// A firm edge where the page meets the bottom bar, so moves never show through the buttons
/// (Alex, 2026-11-13: the photo buttons sat on top of Play the line).
private struct HardBottomEdge: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content.scrollEdgeEffectStyle(.hard, for: .bottom)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

/// The bottom bar is a solid strip, set into the page with a hairline on top, so the board and
/// the Tilted switch never show through the step buttons. On iOS 26 the scroll edge alone left
/// it see-through (Alex, 2026-11-13: "I thought it was set into the page and not floating").
private struct SolidBottomBar: ViewModifier {
    let theme: BoardTheme

    func body(content: Content) -> some View {
        content
            .background {
                // The sheet's own backdrop, so the strip reads as part of the page.
                TrainingBackdrop(theme: theme, wash: false)
                    .clipped()
                    .ignoresSafeArea(edges: .bottom)
            }
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(Color.primary.opacity(0.08))
                    .frame(height: 1)
            }
    }
}

/// A big tappable row on the analyzer's first screen.
private struct StartCard: View {
    let symbol: String
    let title: String
    let detail: String
    let theme: BoardTheme
    var isLoading = false

    var body: some View {
        HStack(spacing: 14) {
            Glyph(name: symbol, size: 28)
                .foregroundStyle(theme.homeMetalAccent)
                .frame(width: 44, height: 44)
                .background(theme.homeMetalAccent.opacity(0.15), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.app(.headline))
                Text(detail).font(.app(.subheadline)).foregroundStyle(.quiet)
            }
            Spacer()
            if isLoading {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: "chevron.right")
                    .font(.app(.footnote, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(14)
        .background(Panel(theme: theme))
        .contentShape(Rectangle())
    }
}

/// The rounded glass panel used across the analyzer, outlined in color to draw the eye.
struct Panel: View {
    let theme: BoardTheme
    var highlight: Color?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        GlassSurface(shape: shape)
            .overlay {
                if let highlight {
                    shape.strokeBorder(highlight, lineWidth: 1.5)
                        .shadow(color: highlight.opacity(theme.glows ? 0.45 : 0), radius: 10)
                }
            }
    }
}

// MARK: - Editor

/// Fix up the position: tap a piece below, then tap squares to place it.
struct BoardEditorView: View {
    @Bindable var session: ScanSession
    let theme: BoardTheme

    private enum Tool: Hashable {
        case piece(PositionDraft.Token)
        case eraser
    }

    @State private var tool: Tool = .piece(.init(.pawn, .white))
    @State private var showingPhoto = false
    @AppStorage("sculpted3D") private var sculpted3D = true
    @AppStorage(BoardTilt.storageKey) private var tilt = BoardTilt.tilted

    private var accent: Color { theme.homeMetalAccent }
    private var problem: String? {
        session.draft.problems.first?.message(white: "White", black: "Black")
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if session.photo != nil || session.readingFailed {
                    readingBanner
                }

                board

                palette

                Picker("Turn", selection: $session.draft.sideToMove) {
                    Text("White to move").tag(Piece.Color.white)
                    Text("Black to move").tag(Piece.Color.black)
                }
                .pickerStyle(.segmented)

                HStack(spacing: 10) {
                    // Turns the pieces around, for a photo taken from the other side of the board.
                    editButton("Rotate", symbol: "rotate.right") { session.draft.rotate() }
                        .accessibilityLabel("Rotate the board")
                    editButton("Clear", symbol: "trash") { session.draft.clear() }
                        .accessibilityLabel("Clear the board")
                    editButton("Reset", symbol: "arrow.counterclockwise") {
                        let turn = session.draft.sideToMove
                        session.draft = .standard
                        session.draft.sideToMove = turn
                    }
                    .accessibilityLabel("Reset to the starting position")
                }

                if let problem {
                    Label(problem, systemImage: "exclamationmark.triangle.fill")
                        .font(.app(.subheadline, weight: .medium))
                        .foregroundStyle(Color(hex: 0xFF9A3C))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .transition(.opacity)
                }
            }
            .padding(16)
            .animation(.snappy, value: problem)
        }
        .navigationTitle("Set up position")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Analyze") { session.analyzeDraft() }
                    .fontWeight(.semibold)
                    .disabled(!session.draft.isValid)
            }
        }
        .sheet(isPresented: $showingPhoto) {
            if let photo = session.photo {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFit()
                    .padding()
                    .presentationDetents([.medium, .large])
            }
        }
    }

    private var readingBanner: some View {
        HStack(alignment: .top, spacing: 12) {
            if let photo = session.photo {
                Button { showingPhoto = true } label: {
                    Image(uiImage: photo)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Show your photo")
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(session.readingFailed ? "Couldn't read it" : "Your photo")
                    .font(.app(.headline))
                if let note = session.readingNote {
                    Text(note)
                        .font(.app(.subheadline))
                        .foregroundStyle(.quiet)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Panel(theme: theme, highlight: session.readingFailed ? Color(hex: 0xFF9A3C) : nil))
    }

    /// The same board as the analysis and the games: the real 3D board, tilted or flat from above,
    /// with the Tilted / Flat switch under it, when the look has one and 3D pieces are on;
    /// otherwise the flat board. A tap on a square places the chosen piece, as before.
    @ViewBuilder
    private var board: some View {
        if BoardView.playsIn3D(theme, setting: sculpted3D) {
            VStack(spacing: 6) {
                SculptedPositionBoard(pieces: session.draft.pieces, theme: theme,
                                      onTap: { square in place(on: square) },
                                      framing: tilt.framing)
                    .aspectRatio(tilt == .tilted ? CGFloat(SculptedCamera.snugAspect(tilt: AnalysisView.analysisTilt)) : tilt.framing.aspect,
                                 contentMode: .fit)
                    .padding(.horizontal, -16)
                HStack {
                    Spacer(minLength: 0)
                    BoardViewSwitch(theme: theme)
                }
            }
        } else {
            PositionBoard(draft: session.draft, theme: theme) { square in
                place(on: square)
            }
        }
    }

    private var palette: some View {
        VStack(spacing: 8) {
            ForEach([Piece.Color.white, .black], id: \.self) { color in
                HStack(spacing: 4) {
                    ForEach([Piece.Kind.king, .queen, .rook, .bishop, .knight, .pawn], id: \.self) { kind in
                        let token = PositionDraft.Token(kind, color)
                        toolButton(.piece(token)) {
                            PieceImage(piece: token.piece(at: .a1), theme: theme, size: 36)
                        }
                        .accessibilityLabel("\(color == .white ? "White" : "Black") \(String(describing: kind))")
                    }
                    if color == .white {
                        toolButton(.eraser) {
                            Image(systemName: "eraser.fill")
                                .font(.app(.title3))
                                .foregroundStyle(.secondary)
                                .frame(width: 36, height: 36)
                        }
                        .accessibilityLabel("Eraser")
                    } else {
                        Color.clear.frame(width: 44, height: 44)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func toolButton<Content: View>(_ option: Tool, @ViewBuilder label: () -> Content) -> some View {
        let isSelected = tool == option
        return Button {
            tool = option
        } label: {
            label()
                .frame(width: 44, height: 44)
                .background {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(isSelected ? accent.opacity(0.22) : Color.secondary.opacity(0.08))
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(isSelected ? accent : .clear, lineWidth: 2)
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func editButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy) { action() }
        } label: {
            Label(title, systemImage: symbol)
                .font(.app(.subheadline, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        // Three to a row: in very big letters each word broke in two.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    /// Places the chosen piece, or takes it off if it's already there.
    private func place(on square: Square) {
        withAnimation(.snappy(duration: 0.2)) {
            switch tool {
            case .eraser:
                session.draft[square] = nil
            case .piece(let token):
                session.draft[square] = session.draft[square] == token ? nil : token
            }
        }
    }
}

// MARK: - Analysis

/// Stockfish's two best moves for the position, drawn as arrows, on a board to explore: move
/// any piece and see the best answer, step through the moves, or play out the best line.
struct AnalysisView: View {
    let theme: BoardTheme
    /// Who "Play from here" plays, and on what clock.
    var rival = "the computer"
    var clock: TimeControl = .unlimited
    /// The rival of a game in progress that starting this one would cost.
    var forfeits: String?
    /// The photo the position was read from, and what the reader wasn't sure of.
    var photo: UIImage?
    var photoDoubts: String?
    /// Opens the editor on the board's pieces, to fix one the reader got wrong. Offered with the photo.
    var onEditPieces: ((PositionDraft) -> Void)?
    /// Gives the board's position to the other side to move, for a fresh analysis; also passes
    /// whether the board is turned round now, so it stays that way.
    var onSwitchTurn: ((PositionDraft, Bool) -> Void)?
    /// Take a photo and Upload a photo, for a new board, when the analyzer offers them.
    var photoButtons: AnalysisPhotoButtons?
    /// The photo is still being read: an empty board, "Reading your board…" and Stop, with no
    /// engine yet (Alex, 2026-11-13: the board right away instead of a waiting screen).
    var readingPhoto = false
    /// Stop gives up on the read, for setting the pieces up by hand.
    var onStopReading: (() -> Void)?
    /// Backing out while it's read drops the read, so its analysis can't open later.
    var onLeaveReading: (() -> Void)?
    /// The page's title: "Analysis", or the saved game's opponent.
    var title = "Analysis"
    let onPlay: (PositionDraft) -> Void

    @State private var model: AnalysisModel
    @State private var flipped: Bool
    @State private var showingPhoto = false
    @State private var showingHelp = false
    @State private var confirmingPlay = false
    /// The two lines as last shown, kept to hold their place while the next position is looked at.
    @State private var lastLines: [LineText] = []
    @AppStorage("haptics") private var hapticsOn = true
    @AppStorage("sculpted3D") private var sculpted3D = true
    @AppStorage(BoardTilt.storageKey) private var tilt = BoardTilt.tilted

    /// A line as it reads on screen: its first move, its score and the moves after.
    private struct LineText: Equatable {
        let move: String?
        let score: String
        let line: String
    }

    /// `model` is the board to pick up where it was left, when there is one.
    init(draft: PositionDraft, theme: BoardTheme, engine: ChessEngine?, model: AnalysisModel? = nil,
         rival: String = "the computer",
         clock: TimeControl = .unlimited, forfeits: String? = nil,
         photo: UIImage? = nil, photoDoubts: String? = nil, onEditPieces: ((PositionDraft) -> Void)? = nil,
         onSwitchTurn: ((PositionDraft, Bool) -> Void)? = nil,
         photoButtons: AnalysisPhotoButtons? = nil,
         readingPhoto: Bool = false, onStopReading: (() -> Void)? = nil, onLeaveReading: (() -> Void)? = nil,
         title: String = "Analysis", startFlipped: Bool? = nil,
         onPlay: @escaping (PositionDraft) -> Void) {
        self.theme = theme
        self.rival = rival
        self.clock = clock
        self.forfeits = forfeits
        self.photo = photo
        self.photoDoubts = photoDoubts
        self.onEditPieces = onEditPieces
        self.onSwitchTurn = onSwitchTurn
        self.photoButtons = photoButtons
        self.readingPhoto = readingPhoto
        self.onStopReading = onStopReading
        self.onLeaveReading = onLeaveReading
        self.title = title
        self.onPlay = onPlay
        let sounds: SoundPlaying? = engine == nil ? nil : SoundPlayer.shared
        _model = State(initialValue: model ?? AnalysisModel(draft: draft, engine: engine, sounds: sounds))
        _flipped = State(initialValue: startFlipped ?? (draft.sideToMove == .black))
    }

    /// A board already part way through, for pictures in the tests.
    init(model: AnalysisModel, theme: BoardTheme, photo: UIImage? = nil, photoDoubts: String? = nil,
         onEditPieces: ((PositionDraft) -> Void)? = nil, onSwitchTurn: ((PositionDraft, Bool) -> Void)? = nil,
         title: String = "Analysis", onPlay: @escaping (PositionDraft) -> Void = { _ in }) {
        self.theme = theme
        self.title = title
        self.photo = photo
        self.photoDoubts = photoDoubts
        self.onEditPieces = onEditPieces
        self.onSwitchTurn = onSwitchTurn
        self.onPlay = onPlay
        _model = State(initialValue: model)
        _flipped = State(initialValue: model.start.sideToMove == .black)
    }

    /// The side the person takes from here: the one to move.
    private var sideName: String { model.draft.sideToMove == .white ? "White" : "Black" }
    private var otherSideName: String { model.draft.sideToMove == .white ? "Black" : "White" }

    private var accent: Color { theme.homeMetalAccent }

    /// The last move's squares and the piece picked up, tinted.
    private var tints: [Square: Color] {
        var tints: [Square: Color] = [:]
        if let last = model.lastMove {
            tints[last.from] = accent.opacity(0.22)
            tints[last.to] = accent.opacity(0.34)
        }
        if let selected = model.selected {
            tints[selected] = accent.opacity(0.45)
        }
        if let king = model.kingInCheck {
            tints[king] = Self.checkRed.opacity(0.55)
        }
        return tints
    }

    /// The red the king in check glows, under it on the stone or on the flat square.
    static let checkRed = Color(red: 1, green: 0.23, blue: 0.19)
    private static let checkRedHex: UInt32 = 0xFF3B30

    /// The king in check, lit red on the 3D board's stone.
    private var checkMarks: [SculptedCoachMark] {
        model.kingInCheck.map { [SculptedCoachMark(square: $0, color: Self.checkRedHex)] } ?? []
    }

    /// What happened, under the board: checkmate, stalemate, a draw, check, or why a tapped
    /// piece won't move (Alex picked A, 2026-11-11, and asked for endings there too).
    @ViewBuilder
    private var checkNote: some View {
        if let note = model.statusNote {
            let isEnd = model.ending != nil || model.isDeadDraw
            Label(note, systemImage: isEnd ? "flag.checkered" : "exclamationmark.shield.fill")
                .font(.app(.subheadline, weight: .semibold))
                .foregroundStyle(isEnd ? accent : Self.checkRed)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background((isEnd ? accent : Self.checkRed).opacity(0.14),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .transition(.opacity.combined(with: .move(edge: .top)))
                .accessibilityAddTraits(.isStaticText)
        }
    }

    /// What a pawn the person moved to the last rank becomes: Queen, Rook, Bishop or Knight,
    /// as in a game. A tap beside the pieces leaves the pawn where it was.
    @ViewBuilder
    private var promotionPicker: some View {
        if let promotion = model.promoting {
            GeometryReader { geo in
                PromotionPicker(
                    color: promotion.color, theme: theme,
                    squareSize: min(geo.size.width / 8, geo.size.height / 6),
                    cancel: { withAnimation(.snappy(duration: 0.2)) { model.cancelPromotion() } },
                    choose: { kind in withAnimation(.snappy(duration: 0.2)) { model.promote(to: kind) } }
                )
            }
            .transition(.opacity)
        }
    }

    /// The standing board's tilt here, in degrees: up from the lowest (50), which a scroll
    /// view would otherwise give it, toward the highest (62).
    static let analysisTilt: Float = 58

    /// The board, as in a game: the real 3D board, tilted or flat from above, with the Tilted /
    /// Flat switch under it, when the look has one and 3D pieces are on; otherwise the flat board.
    /// Seen from the side to move at first (the toolbar's button turns it round).
    @ViewBuilder
    private var board: some View {
        let hints = model.selected == nil ? model.hints : []
        if BoardView.playsIn3D(theme, setting: sculpted3D) {
            VStack(spacing: 6) {
                SculptedPositionBoard(pieces: model.draft.pieces, theme: theme, flipped: flipped, hints: hints,
                                      selected: model.selected, targets: model.targets,
                                      lastMove: model.lastMove.map { LastMove(from: $0.from, to: $0.to) },
                                      marks: checkMarks,
                                      onTap: { square in model.tap(square) },
                                      framing: tilt.framing)
                    // Standing, a little taller than the scroll view would leave it: the camera
                    // tips higher, so the board and its pieces come out larger (Alex, 2026-11-08).
                    .aspectRatio(tilt == .tilted ? CGFloat(SculptedCamera.snugAspect(tilt: Self.analysisTilt)) : tilt.framing.aspect,
                                 contentMode: .fit)
                    .overlay { promotionPicker }
                    // Edge to edge, as the game's board runs: out past the screen's own padding.
                    .padding(.horizontal, -16)
                HStack {
                    if !readingPhoto { turn }
                    Spacer(minLength: 0)
                    BoardViewSwitch(theme: theme)
                }
            }
        } else {
            VStack(spacing: 6) {
                PositionBoard(draft: model.draft, theme: theme, flipped: flipped,
                              hints: hints,
                              onTap: { square in model.tap(square) }, tints: tints,
                              selected: model.selected, targets: model.targets)
                    .overlay { promotionPicker }
                    .animation(.snappy(duration: 0.4), value: flipped)
                    .animation(.snappy(duration: 0.22), value: model.draft.fen)
                if onSwitchTurn != nil {
                    HStack {
                        turn
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }

    /// Whose move it is: a White | Black switch, any time, even after moves (Alex, 2026-12-09,
    /// picked A: "toggle between white moving and black moving in order to see the analyzation
    /// of both"). A tap gives the pieces on the board now to the other side and analyzes again;
    /// the board stays turned the way it was. The side in check keeps the move, since giving it
    /// away would leave the waiting king in check.
    @ViewBuilder
    private var turn: some View {
        if let onSwitchTurn {
            let mover = model.draft.sideToMove
            let locked = model.draft.isInCheck(mover)
            HStack(spacing: 0) {
                turnSegment(.white, mover: mover, locked: locked, onSwitchTurn: onSwitchTurn)
                turnSegment(.black, mover: mover, locked: locked, onSwitchTurn: onSwitchTurn)
            }
            .padding(3)
            .frame(maxHeight: 32)
            .glassPane(Capsule())
            .fixedSize(horizontal: true, vertical: false)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Side to move")
        } else {
            Text("\(sideName) to move")
                .font(.app(.caption, weight: .semibold))
                .foregroundStyle(.quiet)
        }
    }

    private func turnSegment(_ color: Piece.Color, mover: Piece.Color, locked: Bool,
                             onSwitchTurn: @escaping (PositionDraft, Bool) -> Void) -> some View {
        let isOn = color == mover
        let name = color == .white ? "White" : "Black"
        return Button {
            guard !isOn, !locked else { return }
            model.stopLine()
            onSwitchTurn(model.draft, flipped)
        } label: {
            HStack(spacing: 5) {
                Circle()
                    .fill(color == .white ? Color.white : Color(white: 0.12))
                    .overlay { Circle().strokeBorder(Color.primary.opacity(0.45), lineWidth: 0.75) }
                    .frame(width: 9, height: 9)
                Text(name)
            }
            .font(.app(.footnote, weight: .semibold))
            .foregroundStyle(isOn ? Color.primary : Color.quiet)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .frame(maxHeight: .infinity)
            .background {
                if isOn {
                    Capsule()
                        .fill(accent.opacity(0.22))
                        .overlay { Capsule().strokeBorder(accent.opacity(0.5), lineWidth: 0.75) }
                }
            }
            .contentShape(Capsule())
            .opacity(!isOn && locked ? 0.45 : 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name) to move")
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityHint(isOn ? "" : locked ? "\(sideName) is in check and must move"
                                          : "Gives the move to \(name) and analyzes again")
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if readingPhoto {
                    // The same rows over the board as the analysis has, so the board keeps its
                    // place when the reading lands and only its pieces and arrows arrive.
                    readingPhotoRow
                    readingHeader
                    board
                        .allowsHitTesting(false)
                } else {
                    photoRow
                    header
                    board
                        .sensoryFeedback(.selection, trigger: model.selected) { _, new in hapticsOn && new != nil }
                        .sensoryFeedback(.warning, trigger: model.showsCheckNote) { _, new in hapticsOn && new }
                    checkNote
                    madeMoves
                    lines
                    playFromHere
                    help
                }
            }
            .padding(16)
            .animation(.snappy, value: model.lines)
            .onChange(of: model.lines, initial: true) {
                if !model.lines.isEmpty { lastLines = lineTexts }
            }
            .animation(.snappy(duration: 0.25), value: model.statusNote)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // A slim strip at the bottom (Alex, 2026-11-13, "Lets do A"): plain gold icons with
            // no bubbles, one gold Play the line pill in the middle, and the strip runs to the
            // very bottom edge so the page never peeks out under it.
            if !readingPhoto {
            HStack(spacing: 4) {
                stepper
                if let photoButtons {
                    Divider().frame(height: 28)
                    HStack(spacing: 0) {
                        photoButtons
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(PhotoPillStyle(accent: accent))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .modifier(SolidBottomBar(theme: theme))
            }
        }
        .modifier(HardBottomEdge())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if readingPhoto, let onStopReading {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Stop", action: onStopReading)
                        .accessibilityLabel("Stop reading the photo")
                        .accessibilityHint("Then set up the pieces by hand")
                }
            } else {
                ToolbarItem(placement: .primaryAction) {
                    Button { flipped.toggle() } label: {
                        Label {
                            Text("Flip board")
                        } icon: {
                            Glyph(name: Glyphs.flip, size: 24)
                        }
                    }
                }
            }
        }
        .task { if !readingPhoto { await model.run() } }
        .onDisappear { if readingPhoto { onLeaveReading?() } }
        .onDisappear { model.stopLine() }
        .confirmationDialog("Start from this position?", isPresented: $confirmingPlay, titleVisibility: .visible) {
            Button("Play from here", role: .destructive) {
                model.stopLine()
                onPlay(model.draft)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if let forfeits {
                Text("Your game against \(forfeits) will be abandoned.")
            }
        }
        .sheet(isPresented: $showingPhoto) {
            if let photo {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFit()
                    .padding()
                    .presentationDetents([.medium, .large])
            }
        }
    }

    // MARK: Play from here

    @ViewBuilder
    private var playFromHere: some View {
        if model.ending == nil && !model.isDeadDraw {
            let clockNote = clock == .unlimited ? "" : " · \(clock.name)"
            Button {
                if forfeits != nil {
                    confirmingPlay = true
                } else {
                    model.stopLine()
                    onPlay(model.draft)
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 13, weight: .bold))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Play from here")
                            .font(.app(.subheadline, weight: .semibold))
                        Text("As \(sideName) vs \(rival)\(clockNote)")
                            .font(.app(.caption))
                            .foregroundStyle(.quiet)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.app(.caption, weight: .bold))
                        .foregroundStyle(.tertiary)
                }
                .foregroundStyle(Color.primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassPane(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Play from here as \(sideName) against \(rival)\(clockNote)")
        }
    }

    // MARK: Help

    /// At the foot of the page, the short directions for Analyze (Alex, 2026-11-09: "so people
    /// don't get confused"), unrolled as a scroll in the app (2026-11-11), not the website.
    private var help: some View {
        Button { showingHelp = true } label: {
            Label("How Analyze works", systemImage: "questionmark.circle")
                .font(.app(.footnote, weight: .semibold))
                .foregroundStyle(.quiet)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
        .accessibilityHint("Shows how Analyze works")
        .sheet(isPresented: $showingHelp) { AnalyzeHelpScroll() }
    }

    // MARK: The photo

    /// Over the empty board while the photo is read, where the verdict will be: the knight
    /// tracing itself, what's happening, and the bar at rest. The verdict takes its place in
    /// about three seconds, and the board under it doesn't move.
    private var readingHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                KnightTraceMark()
                    .frame(width: 16, height: 20)
                Text("Reading your board…")
                    .font(.app(.headline))
                Spacer()
            }
            EvaluationBar(winningChances: 0, theme: theme)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Reading your board")
    }

    /// The photo being read, in the row the analysis keeps it in. Edit position waits for the reading.
    @ViewBuilder
    private var readingPhotoRow: some View {
        if let photo {
            PhotoSourceRow(photo: photo, doubts: nil, theme: theme, canEdit: false) {
                showingPhoto = true
            } onEdit: {}
        }
    }

    /// The photo the position was read from, with the way to fix its pieces.
    @ViewBuilder
    private var photoRow: some View {
        if let photo, let onEditPieces {
            PhotoSourceRow(photo: photo, doubts: photoDoubts, theme: theme) {
                showingPhoto = true
            } onEdit: {
                model.stopLine()
                onEditPieces(model.draft)
            }
        }
    }

    // MARK: Who's better

    @ViewBuilder
    private var header: some View {
        if let ending = model.ending {
            Text(ending)
                .font(.app(.title2, weight: .bold))
                .foregroundStyle(accent)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            // While the next position is first looked at, the last verdict stays (dimmed) and
            // the bar holds, rather than both swinging to even and back on every move.
            let shown = model.shownEvaluationForWhite
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(headline)
                        .font(.app(.headline))
                    Spacer()
                    if let shown {
                        Text(shown.label)
                            .font(.app(.headline).monospacedDigit())
                            .contentTransition(.numericText())
                    }
                }
                .opacity(model.isHoldingLastAnswer ? 0.5 : 1)
                .animation(.easeOut(duration: 0.15), value: model.isHoldingLastAnswer)
                EvaluationBar(winningChances: shown?.winningChances ?? 0, theme: theme)
            }
        }
    }

    /// The verdict, or why there isn't one.
    private var headline: String {
        if let shown = model.shownEvaluationForWhite {
            return AnalysisModel.verdict(shown, white: "White", black: "Black")
        }
        if model.failed {
            return model.draft.problems.first?.message(white: "White", black: "Black") ?? "Couldn't evaluate this position"
        }
        return "Thinking"
    }

    // MARK: Stepping through

    /// Back to the start, a move back, play the best line, a move ahead.
    private var stepper: some View {
        HStack(spacing: 0) {
            stepButton("backward.end.fill", label: "Back to the start", enabled: model.canGoBack) { model.rewind() }
            stepButton("chevron.backward", label: "Move back", enabled: model.canGoBack) { model.back() }
            Button {
                if model.isPlayingLine { model.stopLine() } else { model.playLine() }
            } label: {
                // In the bottom bar beside the photo buttons, a narrow phone shows just "Play".
                ViewThatFits(in: .horizontal) {
                    playLabel(model.isPlayingLine ? "Pause" : "Play the line")
                    playLabel(model.isPlayingLine ? "Pause" : "Play")
                }
            }
            .accessibilityLabel(model.isPlayingLine ? "Pause" : "Play the line")
            .buttonStyle(GoldPlayStyle(theme: theme))
            .layoutPriority(1)
            .disabled(!model.isPlayingLine && !model.canPlayLine)
            .accessibilityHint("Plays the engine's best line out on the board, a move at a time")
            stepButton("chevron.forward", label: "Move ahead", enabled: model.canGoForward) { model.forward() }
        }
    }

    private func playLabel(_ title: String) -> some View {
        Label(title, systemImage: model.isPlayingLine ? "pause.fill" : "play.fill")
            .font(.app(.subheadline, weight: .semibold))
            .lineLimit(1)
            .fixedSize()
            .contentTransition(.symbolEffect(.replace))
    }

    private func stepButton(_ symbol: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.app(.body, weight: .semibold))
        }
        .buttonStyle(PlainStepStyle(accent: accent))
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    /// The moves made on the board, to jump back to; or how to make one.
    @ViewBuilder
    private var madeMoves: some View {
        let made = model.movesMade
        if model.leavesGameAt != nil {
            // Off the game's own moves, trying an idea: one tap back to the real game.
            Button {
                withAnimation(.snappy) { model.backToGame() }
            } label: {
                Label("Back to the game", systemImage: "arrow.uturn.backward")
                    .font(.app(.subheadline, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Puts the game's own moves back on the board")
        }
        if made.isEmpty {
            Text(model.ending == nil
                 ? "Tap a piece to move it and see the best answer, or tap Play the line to watch the best moves play out."
                 : "Go back to try another move.")
                .font(.app(.footnote))
                .foregroundStyle(.quiet)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        moveChip("Start", on: model.cursor == 0, ahead: false, id: -1) { model.rewind() }
                        ForEach(made, id: \.index) { move in
                            moveChip(move.label, on: model.cursor == move.index + 1, ahead: move.index >= model.cursor,
                                     id: move.index) { model.jump(to: move.index) }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
                .onChange(of: model.cursor) { _, cursor in
                    withAnimation(.snappy) { reader.scrollTo(cursor - 1, anchor: .center) }
                }
            }
        }
    }

    private func moveChip(_ text: String, on: Bool, ahead: Bool, id: Int, action: @escaping () -> Void) -> some View {
        let waiting: Color = theme.screenIsDark ? Color.secondary.opacity(0.7) : Color.faintInk
        return Button(action: action) {
            Text(text)
                .font(.app(.subheadline, weight: on ? .semibold : .regular).monospacedDigit())
                .foregroundStyle(on ? accent : (ahead ? waiting : Color.primary))
                .padding(.horizontal, 10)
                .frame(minHeight: 34)
                .background {
                    Capsule().fill(on ? accent.opacity(0.18) : Color.secondary.opacity(0.1))
                }
        }
        .buttonStyle(.plain)
        .id(id)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: The two lines

    @ViewBuilder
    private var lines: some View {
        if model.ending == nil {
            // While the next position is first looked at, the last two lines stay, dimmed and
            // not for tapping, so the panel doesn't fold shut and open again on every move.
            let live = lineTexts
            let holding = live.isEmpty && model.isThinking
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array((holding ? lastLines : live).enumerated()), id: \.offset) { index, text in
                    Button {
                        guard !holding, index < model.lines.count, let uci = model.lines[index].firstMove else { return }
                        model.play(uci, fromLine: true)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                ArrowSample(color: index == 0 ? theme.bestArrow : theme.secondArrow, dashed: index != 0)
                                Text(index == 0 ? "Best" : "Next best")
                                    .font(.app(.subheadline))
                                    .foregroundStyle(.quiet)
                                if let move = text.move {
                                    Text(move)
                                        .font(.app(.headline))
                                }
                                Spacer()
                                Text(text.score)
                                    .font(.app(.subheadline, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(.quiet)
                            }
                            Text(text.line)
                                .font(.app(.footnote))
                                .foregroundStyle(.quiet)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(holding)
                    .opacity(holding ? 0.45 : 1)
                    .accessibilityElement(children: .combine)
                    .accessibilityHint("Plays this move on the board")
                }
                HStack(spacing: 8) {
                    if model.isThinking {
                        KnightWait(size: 16)
                        Text(model.depth == 0 ? "Stockfish is thinking" : "Looking deeper")
                    } else if model.failed {
                        Image(systemName: "exclamationmark.triangle.fill")
                        Text("The engine didn't answer. Go back and try again.")
                    } else if model.depth > 0 {
                        Image(systemName: "checkmark.seal.fill").foregroundStyle(accent)
                        Text("Checked by Stockfish 17. Tap a line to play its move.")
                    }
                }
                .font(.app(.footnote))
                .foregroundStyle(.quiet)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Panel(theme: theme))
        }
    }

    private func scoreLabel(_ line: EngineLine) -> String {
        (model.draft.sideToMove == .white ? line.evaluation : line.evaluation.flipped).label
    }

    /// The engine's two lines as they read on screen now.
    private var lineTexts: [LineText] {
        model.lines.prefix(2).enumerated().map { index, line in
            LineText(move: index < model.hints.count ? model.hints[index].san : nil,
                     score: scoreLabel(line), line: model.readable(line))
        }
    }
}

/// Over the analysis of a photo: the photo to compare with, what the reader wasn't sure of,
/// and the way to fix a piece it got wrong (Alex, 2026-11-06: "maybe have an option somewhere
/// to add pieces after analyze").
private struct PhotoSourceRow: View {
    let photo: UIImage
    let doubts: String?
    let theme: BoardTheme
    /// False while the photo is still being read: there are no pieces to edit yet.
    var canEdit = true
    let onShowPhoto: () -> Void
    let onEdit: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onShowPhoto) {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 40, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Show your photo")
            VStack(alignment: .leading, spacing: 2) {
                Text("From your photo")
                    .font(.app(.subheadline, weight: .semibold))
                if let doubts {
                    Text(doubts)
                        .font(.app(.footnote))
                        .foregroundStyle(.quiet)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            Button(action: onEdit) {
                Label("Edit position", systemImage: "square.and.pencil")
                    .font(.app(.subheadline, weight: .semibold))
                    .lineLimit(1)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(!canEdit)
            .accessibilityHint("Move, add or take off pieces, or change whose turn it is, then analyze again")
        }
        .padding(10)
        .background(Panel(theme: theme, highlight: doubts == nil ? nil : Color(hex: 0xFF9A3C)))
    }
}

/// A bar split between the two sides by how likely each is to win.
struct EvaluationBar: View {
    let winningChances: Double
    let theme: BoardTheme

    var body: some View {
        GeometryReader { geo in
            let share = CGFloat((winningChances + 1) / 2)
            ZStack(alignment: .leading) {
                Capsule().fill(theme.blackSide.opacity(theme.isDark ? 0.85 : 1))
                Capsule()
                    .fill(theme.whiteSide)
                    .frame(width: max(8, geo.size.width * share))
                    .shadow(color: theme.glows ? theme.whiteSide.opacity(0.7) : .clear, radius: 6)
            }
            .overlay(Capsule().strokeBorder(Color.secondary.opacity(0.3), lineWidth: 0.5))
        }
        .frame(height: 10)
        .animation(.snappy(duration: 0.5), value: winningChances)
        .accessibilityHidden(true)
    }
}

// MARK: - Camera

/// The system camera, for snapping a real board.
struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    @MainActor
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker

        init(_ parent: CameraPicker) {
            self.parent = parent
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                parent.onImage(image)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
