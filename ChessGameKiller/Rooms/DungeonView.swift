import SwiftUI

/// The Dungeon's cells: the endgames where the side to move must save a worse position, one a
/// day, the same for everyone that day. Holding the draw escapes the cell. Escapes are kept by
/// day ("2026-11-14": the cell's study), so each day's cell counts once.
enum DungeonCells {
    static let escapesKey = "dungeon.escapes"

    /// Every cell, easiest first: the draws to hold from the endgame library.
    static func all(_ content: GrandmasterContent = .shared) -> [EndgameStudy] {
        content.endgames.filter { $0.goal == .draw }.sorted { $0.level < $1.level }
    }

    private static func gregorian(_ calendar: Calendar) -> Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = calendar.timeZone
        return result
    }

    /// Days since 2026-01-01 in Gregorian calendar: the cell turns at midnight in the player's timezone.
    static func dayNumber(_ date: Date = .now, calendar: Calendar = .current) -> Int {
        let g = gregorian(calendar)
        let start = g.date(from: DateComponents(year: 2026, month: 1, day: 1)) ?? .distantPast
        return g.dateComponents([.day], from: g.startOfDay(for: start),
                                to: g.startOfDay(for: date)).day ?? 0
    }

    static func today(_ date: Date = .now, cells: [EndgameStudy] = all(), calendar: Calendar = .current) -> EndgameStudy? {
        guard !cells.isEmpty else { return nil }
        let day = dayNumber(date, calendar: calendar)
        return cells[((day % cells.count) + cells.count) % cells.count]
    }

    static func dayKey(_ date: Date = .now, calendar: Calendar = .current) -> String {
        let g = gregorian(calendar)
        let parts = g.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func escapes(_ defaults: UserDefaults = .standard) -> [String: String] {
        defaults.dictionary(forKey: escapesKey) as? [String: String] ?? [:]
    }

    /// Escapes saved under the phone's own calendar by an older build, renamed (`Trainer.gregorianDay`).
    static func renameOldDays(_ defaults: UserDefaults = .standard, calendar: Calendar = .current, now: Date = .now) {
        let old = escapes(defaults)
        let new = Dictionary(old.map { (Trainer.gregorianDay($0.key, writtenIn: calendar, now: now), $0.value) },
                             uniquingKeysWith: { kept, _ in kept })
        if new != old { defaults.set(new, forKey: escapesKey) }
    }

    static func escapedCount(_ defaults: UserDefaults = .standard) -> Int { escapes(defaults).count }

    static func escapedToday(_ date: Date = .now, defaults: UserDefaults = .standard) -> Bool {
        escapes(defaults)[dayKey(date)] != nil
    }

    /// The studies ever escaped from, as a cell.
    static func escapedStudies(_ defaults: UserDefaults = .standard) -> Set<String> {
        Set(escapes(defaults).values)
    }

    static func markEscaped(_ study: EndgameStudy, on date: Date = .now, defaults: UserDefaults = .standard) {
        var all = escapes(defaults)
        all[dayKey(date)] = study.id
        defaults.set(all, forKey: escapesKey)
    }

    /// Escapes on days in a row, up to today (or yesterday, while today's cell is still locked).
    static func run(_ date: Date = .now, defaults: UserDefaults = .standard, calendar: Calendar = .current) -> Int {
        let g = gregorian(calendar)
        let all = escapes(defaults)
        var day = date
        if all[dayKey(day, calendar: g)] == nil {
            day = g.date(byAdding: .day, value: -1, to: day) ?? day
        }
        var count = 0
        while all[dayKey(day, calendar: g)] != nil {
            count += 1
            day = g.date(byAdding: .day, value: -1, to: day) ?? day
        }
        return count
    }
}

/// The Dungeon (Alex's pick, 2026-11-14): you start in a losing spot and must save the game to
/// escape. A new cell each day. The cell plays as an endgame against perfect defence.
struct DungeonView: View {
    let theme: BoardTheme
    @State private var playing: EndgameStudy?
    /// The cell that was entered, kept until it is left: at midnight "today's cell" becomes
    /// another one, and an escape belongs to the cell that was played.
    @State private var entered: EndgameStudy?
    @State private var enteredOn: Date?
    /// Bumped when a cell is left, so the escape shows at once.
    @State private var refresh = 0
    /// How many times the cell had been held before this visit.
    @State private var heldBefore = 0
    /// The cell just escaped, its lock still drawn shut for a beat so it is seen to open.
    @State private var opening: EndgameStudy.ID?
    /// Counts the escapes seen, for the buzz and the lock's bounce.
    @State private var escapes = 0
    @State private var escapeTask: Task<Void, Never>?
    @AppStorage("haptics") private var hapticsOn = true
    /// The player's XP, handed on to the cell: an escape is training.
    @Environment(TrainingStore.self) private var training: TrainingStore?

    var body: some View {
        let cells = DungeonCells.all()
        ScrollView {
            VStack(spacing: 14) {
                Text("You start in a losing spot. Save the game to escape. A new cell opens each day.")
                    .font(.app(.subheadline, weight: .medium))
                    .foregroundStyle(CastleStyle.ink2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
                if let cell = DungeonCells.today(cells: cells) {
                    todayCard(cell, number: (cells.firstIndex(of: cell) ?? 0) + 1)
                }
                CastleSectionTitle(text: "The cells")
                cellRow(cells)
            }
            .id(refresh)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .sensoryFeedback(.success, trigger: escapes) { _, _ in hapticsOn }
        .fullScreenCover(item: $playing, onDismiss: noteEscape) { study in
            // Alone: holding the cell ends on Done, back here where the lock opens, not on the
            // next study of Learn's endgame course.
            EndgameView(study: study, theme: theme, alone: true)
                .screenScheme(theme)
                .environment(EndgameProgress.shared)
                .environment(training)
        }
        .onDisappear {
            escapeTask?.cancel()
            escapeTask = nil
        }
    }

    private func todayCard(_ cell: EndgameStudy, number: Int) -> some View {
        let escaped = DungeonCells.escapedToday() && opening != cell.id
        let run = DungeonCells.run()
        return CastleCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: escaped ? "lock.open.fill" : "lock.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(escaped ? CastleStyle.gold : CastleStyle.ink)
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.bounce, value: escapes)
                    Text("TODAY'S CELL · \(number)")
                        .font(.custom(CastleStyle.titleFont, size: 15, relativeTo: .headline))
                        .tracking(1.5)
                        .foregroundStyle(CastleStyle.ink)
                    Spacer(minLength: 0)
                    Text(cell.levelName)
                        .font(.app(.caption, weight: .semibold))
                        .foregroundStyle(CastleStyle.gold)
                }
                Text(escaped ? "You escaped today. A new cell opens tomorrow."
                     : "Play \(cell.player.displayName). Hold on for \(cell.movesToHold) good moves and the door opens.")
                    .font(.app(.body, weight: .medium))
                    .foregroundStyle(CastleStyle.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if run > 1 {
                    Label("\(run) days in a row", systemImage: "flame.fill")
                        .font(.app(.footnote, weight: .semibold))
                        .foregroundStyle(CastleStyle.gold)
                }
                Button {
                    heldBefore = EndgameProgress.shared.records[cell.id]?.completions ?? 0
                    entered = cell
                    enteredOn = .now
                    playing = cell
                } label: {
                    Text(escaped ? "Play it again" : "Enter the cell")
                        .font(.app(.headline))
                        .foregroundStyle(escaped ? CastleStyle.ink : Polish.onMetal)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background {
                            if escaped {
                                Capsule().fill(CastleStyle.panel)
                            } else {
                                // The app's gold button, lit as in a dark room: the castle is
                                // always night, as the rivals' hall is.
                                PolishedFill(shape: Capsule())
                                    .environment(\.polishMetal, nil)
                                    .environment(\.colorScheme, .dark)
                            }
                        }
                        .overlay { Capsule().strokeBorder(CastleStyle.edge, lineWidth: escaped ? 0.75 : 0) }
                        // The metal takes no touches, so the whole capsule is named as the target.
                        .contentShape(Capsule())
                }
                .buttonStyle(HomeStagePress())
            }
        }
    }

    /// One lock for every cell, open once escaped.
    private func cellRow(_ cells: [EndgameStudy]) -> some View {
        var escaped = DungeonCells.escapedStudies()
        if let opening { escaped.remove(opening) }
        return CastleCard(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 0) {
                    ForEach(cells) { cell in
                        Image(systemName: escaped.contains(cell.id) ? "lock.open.fill" : "lock.fill")
                            .contentTransition(.symbolEffect(.replace))
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(escaped.contains(cell.id) ? CastleStyle.gold : CastleStyle.ink2.opacity(0.6))
                            .frame(maxWidth: .infinity)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("\(escaped.count) of \(cells.count) cells escaped")
                Text("\(cells.filter { escaped.contains($0.id) }.count) of \(cells.count) cells escaped")
                    .font(.app(.footnote, weight: .semibold))
                    .foregroundStyle(CastleStyle.ink2)
                    .accessibilityHidden(true)
            }
        }
    }

    /// Back from the cell: held today, it's an escape.
    private func noteEscape() {
        guard let cell = entered ?? DungeonCells.today() else { return }
        let day: Date = enteredOn ?? .now
        entered = nil
        enteredOn = nil
        guard let record = EndgameProgress.shared.records[cell.id],
              record.completions > heldBefore else { return }
        let firstEscape = !DungeonCells.escapedToday(day)
        DungeonCells.markEscaped(cell, on: day)
        guard firstEscape else {
            refresh += 1
            return
        }
        // The door opens: the lock stays shut for a beat, then swings open with a buzz and
        // the chime, so the escape is seen rather than found already done.
        opening = cell.id
        escapeTask?.cancel()
        escapeTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { opening = nil }
            escapes += 1
            SoundPlayer.shared.play(.win)
        }
    }
}
