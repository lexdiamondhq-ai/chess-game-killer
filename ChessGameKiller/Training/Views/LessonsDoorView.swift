import ChessKit
import SwiftUI

/// Coach Leo's course, behind the Lessons door: the Traffic Light habit, then the units
/// of the journey. Only the unit the learner is on is open; the rest fold away.
struct LessonsDoorView: View {
    let theme: BoardTheme
    @Environment(TrainingStore.self) private var store
    @State private var lesson: Lesson?
    @State private var session: SessionPlan?
    @State private var open: Set<String> = []
    @State private var offer: PremiumFeature?

    var body: some View {
        TrainScreen(theme: theme, title: "Lessons",
                    intro: "\(Coach.current.title)'s course, from your first moves to winning endgames.") {
            if let library = store.library {
                let units = library.course.units
                let completedUnits = units.filter { unit in
                    !unit.lessons.isEmpty && unit.lessons.allSatisfy { store.isDone($0) }
                }.count
                HabitCard(library: library, theme: theme) { lesson = $0 }
                HStack(alignment: .center) {
                    SectionLabel(text: "The course", note: "\(completedUnits) of \(units.count)")
                }
                .padding(.horizontal, 4)
                .padding(.top, 10)
                .padding(.bottom, 2)

                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(units.enumerated()), id: \.element.id) { index, unit in
                        let isLast = index == units.count - 1
                        let unitOpen = open.contains(unit.id)
                        let isCurrent = currentUnit?.id == unit.id
                        UnitCard(unit: unit, library: library, theme: theme, isOpen: unitOpen,
                                 isCurrent: isCurrent, isFirst: index == 0, isLast: isLast) {
                            withAnimation(.snappy) {
                                if open.contains(unit.id) { open.remove(unit.id) } else { open.insert(unit.id) }
                            }
                        } watch: { lesson in
                            // The first five lessons are free; Premium opens the rest.
                            if Premium.shared.opens(.lessons) || library.isFreeLesson(lesson.id) {
                                self.lesson = lesson
                            } else {
                                offer = .lessons
                            }
                        } practice: { skill in
                            session = store.practicePlan(for: skill)
                        }
                    }
                }
                Text("Every drill was checked by Stockfish.")
                    .font(.app(.footnote))
                    .foregroundStyle(Color.faintInk)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
            }
        }
        .onAppear {
            if open.isEmpty, let current = currentUnit {
                open = [current.id]
            }
        }
        .fullScreenCover(item: $lesson) { lesson in
            LessonScreen(lesson: lesson, theme: theme)
                .environment(store)
        }
        .premiumOffer($offer)
        .fullScreenCover(item: $session) { plan in
            SessionView(plan: plan, theme: theme, startsAtOnce: true)
                .environment(store)
        }
    }

    /// The first unit with a lesson still to watch or a skill not yet learned.
    private var currentUnit: CourseUnit? {
        guard let library = store.library else { return nil }
        return library.course.units.first { unit in
            unit.lessons.contains { !store.isDone($0) }
                || unit.skills.compactMap { library.skill($0) }.contains { store.level(of: $0) < 1 }
        } ?? library.course.units.first
    }
}

/// The Traffic Light: three questions before every move, presented in a volumetric smoked-obsidian
/// hero monolith with a luminous fiber-optic light rail.
struct HabitCard: View {
    let library: TrainingLibrary
    let theme: BoardTheme
    let watch: (Lesson) -> Void
    @State private var expanded = false

    var body: some View {
        let colors: [TrainingColor] = [.red, .yellow, .green]
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(.snappy) { expanded.toggle() }
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    fiberOpticBar
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("The Traffic Light")
                                .font(.display(.title3, weight: .semibold))
                                .foregroundStyle(Color(hex: 0xF7F1E5))
                            Text("Three questions before every move")
                                .font(.app(.subheadline))
                                .foregroundStyle(Color(hex: 0xEAE0CE).opacity(0.7))
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Polish.goldBase(dark: true))
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(Color.white.opacity(0.08)))
                            .overlay { Circle().strokeBorder(Color(hex: 0xFFF0D2).opacity(0.18), lineWidth: 0.75) }
                            .rotationEffect(.degrees(expanded ? 180 : 0))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(expanded ? "Hides the three questions" : "Shows the three questions")

            if expanded {
                ForEach(Array(library.course.habit.enumerated()), id: \.offset) { index, light in
                    let color = colors[index % colors.count].color(on: theme)
                    HStack(alignment: .top, spacing: 12) {
                        FiberJewel(color: color, size: 10, breath: Double(index) * 0.42)
                            .padding(.top, 5)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(light.question)
                                .font(.app(.subheadline, weight: .semibold))
                                .foregroundStyle(Color(hex: 0xF7F1E5))
                            Text(light.detail)
                                .font(.app(.footnote))
                                .foregroundStyle(Color(hex: 0xEAE0CE).opacity(0.7))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .transition(.opacity.combined(with: .offset(y: -6)))
                }
                if let first = library.lessons.first {
                    Button {
                        watch(first)
                    } label: {
                        Label("Watch: \(first.title)", systemImage: "play.rectangle.fill")
                    }
                    .buttonStyle(TrainingButtonStyle(theme: theme, prominent: false))
                }
            }
        }
        .padding(18)
        .obsidianHero(shape)
        .environment(\.colorScheme, .dark)
    }

    /// The light rail: the three jewels on their fiber, the habit's name set on the line like an
    /// engraved plate, and the fiber running on into the dark.
    private var fiberOpticBar: some View {
        HStack(spacing: 10) {
            TrafficLightRail(theme: theme)
            Text("CORE HABIT")
                .font(.system(size: 9, weight: .bold))
                .tracking(1.6)
                .foregroundStyle(Polish.goldBase(dark: true).opacity(0.82))
                .fixedSize()
            Capsule()
                .fill(LinearGradient(colors: [Polish.goldBase(dark: true).opacity(0.42), Polish.goldBase(dark: true).opacity(0)],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(height: 1)
        }
        .frame(height: 16)
        .accessibilityHidden(true)
    }
}

/// One unit of the Master's Path: completed/upcoming units sit airily along the vertical golden
/// timeline spine, while an open unit blooms into an elevated smoked Liquid Glass focus card.
struct UnitCard: View {
    let unit: CourseUnit
    let library: TrainingLibrary
    let theme: BoardTheme
    let isOpen: Bool
    var isCurrent = false
    var isFirst = false
    var isLast = false
    let toggle: () -> Void
    let watch: (Lesson) -> Void
    let practice: (Skill) -> Void
    @Environment(TrainingStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Very big letters: a lesson's line may run on, and a drill's button goes under its name.
    private var big: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        let color = theme.glows ? unit.color.color(on: theme) : theme.trainingAccent
        let lessons = unit.lessons.compactMap { library.lesson($0) }
        let skills = unit.skills.compactMap { library.skill($0) }
        let done = lessons.filter { store.isDone($0.id) }.count
        let complete = !lessons.isEmpty && done == lessons.count
        let nextLessonID = lessons.first { !store.isDone($0.id) }?.id

        HStack(alignment: .top, spacing: 14) {
            timelineSpine(complete: complete, active: isOpen || isCurrent, color: color)
            if isOpen {
                expandedCard(lessons: lessons, skills: skills, done: done, complete: complete,
                             nextLessonID: nextLessonID, color: color)
                    // As tall as its words. Left to share out the row's height, it cut a lesson's
                    // title short in big letters and kept the room as air under the card.
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 6)
            } else {
                compactRow(lessons: lessons, done: done, complete: complete, color: color)
                    .padding(.vertical, 10)
            }
        }
    }

    private func timelineSpine(complete: Bool, active: Bool, color: Color) -> some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                Rectangle()
                    .fill(isFirst ? Color.clear : color.opacity(complete || active ? 0.55 : 0.18))
                    .frame(width: 1.5, height: isOpen ? 22 : 18)
                Rectangle()
                    .fill(isLast ? Color.clear : color.opacity(complete ? 0.55 : (active ? 0.4 : 0.16)))
                    .frame(width: 1.5)
                    .frame(maxHeight: .infinity)
            }
            Group {
                if active && !complete {
                    Circle()
                        .fill(RadialGradient(colors: [Color(hex: 0xF9DF9F), Color(hex: 0xC9963D)],
                                             center: .center, startRadius: 0, endRadius: 12))
                        .frame(width: 23, height: 23)
                        .overlay { Circle().fill(Color(hex: 0xFFFDF8)).frame(width: 7, height: 7) }
                        .shadow(color: color.opacity(0.55), radius: 8)
                } else if complete {
                    Circle()
                        .fill(theme.screenIsDark ? Color(hex: 0x1A1816) : Color(hex: 0xFAF6EE))
                        .frame(width: 23, height: 23)
                        .overlay { Circle().strokeBorder(color.opacity(0.65), lineWidth: 1.1) }
                        .overlay {
                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(color)
                        }
                } else {
                    Circle()
                        .fill(theme.screenIsDark ? Color(hex: 0x121316) : Color(hex: 0xF5F2EC))
                        .frame(width: 23, height: 23)
                        .overlay { Circle().strokeBorder(Color.primary.opacity(0.22), lineWidth: 1) }
                        .overlay { Circle().fill(Color.primary.opacity(0.28)).frame(width: 5.5, height: 5.5) }
                }
            }
            .padding(.top, isOpen ? 16 : 12)
        }
        .frame(width: 24)
        .accessibilityHidden(true)
    }

    private func compactRow(lessons: [Lesson], done: Int, complete: Bool, color: Color) -> some View {
        Button(action: toggle) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(unit.title)
                        .font(.display(.headline, weight: .semibold))
                        .foregroundStyle(complete || isCurrent ? Color.primary : Color.quiet)
                    Text(unit.subtitle)
                        .font(.app(.caption))
                        .foregroundStyle(.quiet)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                if !complete, !lessons.isEmpty {
                    Text("\(done)/\(lessons.count)")
                        .font(.app(.caption, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.quiet)
                }
                Image(systemName: "chevron.down")
                    .font(.app(.caption2, weight: .bold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows its lessons")
    }

    private func expandedCard(lessons: [Lesson], skills: [Skill], done: Int, complete: Bool,
                              nextLessonID: String?, color: Color) -> some View {
        let progress = lessons.isEmpty ? 0.0 : Double(done) / Double(lessons.count)
        return VStack(alignment: .leading, spacing: 12) {
            Button(action: toggle) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(unit.title)
                            .font(.display(.headline, weight: .semibold))
                        Text(unit.subtitle)
                            .font(.app(.caption))
                            .foregroundStyle(.quiet)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    if !lessons.isEmpty {
                        Text("\(done)/\(lessons.count)")
                            .font(.app(.caption, weight: .bold).monospacedDigit())
                            .foregroundStyle(color)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(color.opacity(0.14)))
                            .overlay { Capsule().strokeBorder(color.opacity(0.28), lineWidth: 0.6) }
                    }
                    Image(systemName: "chevron.up")
                        .font(.app(.caption2, weight: .bold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Folds the unit")

            if !lessons.isEmpty {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Polish.track(dark: theme.screenIsDark))
                        Capsule()
                            .fill(LinearGradient(colors: [Polish.goldBase(dark: true), Polish.goldCatch(dark: true)],
                                                 startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(progress > 0 ? 12 : 0, geo.size.width * progress))
                    }
                }
                .frame(height: 4)
            }

            ForEach(lessons) { lesson in
                Button {
                    watch(lesson)
                } label: {
                    lessonRow(lesson, color: color, featured: lesson.id == nextLessonID)
                }
                .buttonStyle(.plain)
            }
            ForEach(skills) { skill in
                skillRow(skill, color: color)
            }
        }
        .padding(16)
        .trainingCard(theme, tint: isCurrent ? color.opacity(0.45) : nil)
    }

    private func lessonRow(_ lesson: Lesson, color: Color, featured: Bool) -> some View {
        let isDone = store.isDone(lesson.id)
        let locked: Bool = !Premium.shared.opens(.lessons) && !library.isFreeLesson(lesson.id)
        let washedDone: Bool = isDone && (theme.screenIsDark || theme.screenTone == nil)
        return Group {
            if featured && !isDone {
                HStack(spacing: 11) {
                    TacticalMiniBoard(motif: .forSkill(lesson.skill), size: 46)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lesson.title)
                            .font(.display(.callout, weight: .semibold))
                            .foregroundStyle(.primary)
                        Text(lesson.subtitle)
                            .font(.app(.caption))
                            .foregroundStyle(.quiet)
                            .lineLimit(big ? 6 : 2)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: locked ? "crown.fill" : "play.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Polish.onMetal)
                        .frame(width: 34, height: 34)
                        .background { PolishedFill(shape: Circle()) }
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(Color.primary.opacity(theme.screenIsDark ? 0.055 : 0.04))
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .strokeBorder(Color.primary.opacity(theme.screenIsDark ? 0.12 : 0.08), lineWidth: 0.75)
                }
            } else {
                HStack(spacing: 12) {
                    Group {
                        if locked, !isDone {
                            // The crown in a coin the size of the check and the play mark in this
                            // column. Bare, it broke the row of round icons.
                            Image(systemName: "crown.fill")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(theme.screenIsDark ? Color.black.opacity(0.82) : Color.white)
                                .frame(width: 22, height: 22)
                                .background(Circle().fill(color))
                        } else {
                            Image(systemName: isDone ? "checkmark.circle.fill" : "play.circle.fill")
                                .font(.system(size: 22))
                                .foregroundStyle(washedDone ? color.opacity(0.72) : color)
                        }
                    }
                    .frame(width: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(lesson.title)
                            .font(.display(.callout, weight: .semibold))
                        Text(lesson.subtitle)
                            .font(.app(.caption))
                            .foregroundStyle(.quiet)
                            .lineLimit(big ? 6 : 2)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right")
                        .font(.app(.caption, weight: .bold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 2)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(lesson.title), lesson\(isDone ? ", watched" : "")\(locked ? ", Premium" : "")")
    }

    private func skillRow(_ skill: Skill, color: Color) -> some View {
        let level = store.level(of: skill)
        let mastery = store.mastery(of: skill)
        let hasDrills = !library.drills(for: skill.id).isEmpty
        return HStack(spacing: 12) {
            ZStack {
                ProgressRing(progress: mastery, color: color, lineWidth: 3.5)
                Image(systemName: skill.symbol)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(color)
            }
            .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(skill.title)
                    .font(.app(.subheadline, weight: .semibold))
                Text(TrainingStore.levelName(level))
                    .font(.app(.caption))
                    .foregroundStyle(level >= 2 ? color : Color.quiet)
                if hasDrills, big {
                    practiceButton(skill)
                        .padding(.top, 8)
                }
            }
            Spacer(minLength: 4)
            if hasDrills, !big {
                practiceButton(skill)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func practiceButton(_ skill: Skill) -> some View {
        Button("Practice") { practice(skill) }
            .buttonStyle(TrainingPillStyle(theme: theme))
    }
}
