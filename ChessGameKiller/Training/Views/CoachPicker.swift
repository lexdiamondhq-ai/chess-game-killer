import SwiftUI

/// Leo or Vera: two portraits side by side. Tapping one picks that coach and plays their hello,
/// so the voice is heard before it's chosen. In Settings and on the Train page.
struct CoachPicker: View {
    let theme: BoardTheme
    @State private var choice = CoachChoice.shared
    /// The coach whose hello is playing right now, so their speaker shows the voice moving.
    @State private var speaking: Coach?
    @State private var speakingEnd: Task<Void, Never>?
    @AppStorage("haptics") private var hapticsOn = true

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                ForEach(Coach.allCases) { coach in
                    CoachCard(coach: coach, isSelected: choice.coach == coach, isSpeaking: speaking == coach, theme: theme) {
                        pick(coach)
                    }
                }
            }
            // One line fades out as the other fades in, in the same place: the words never jump.
            ZStack(alignment: .topLeading) {
                ForEach(Coach.allCases) { coach in
                    let on: Bool = choice.coach == coach
                    Text(coach.blurb)
                        .font(.app(.caption))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .opacity(on ? 1 : 0)
                        .offset(y: on ? 0 : 3)
                        .accessibilityHidden(!on)
                }
            }
            .padding(.horizontal, 4)
            .animation(Motion.change, value: choice.coach)
        }
        .sensoryFeedback(.selection, trigger: choice.coach) { _, _ in hapticsOn }
        .onDisappear {
            speakingEnd?.cancel()
            speaking = nil
        }
    }

    private func pick(_ coach: Coach) {
        withAnimation(Motion.change) { choice.coach = coach }
        let length: TimeInterval? = CoachReactions.shared.preview(coach)
        speakingEnd?.cancel()
        guard let length else {
            speaking = nil
            return
        }
        speaking = coach
        speakingEnd = Task { @MainActor in
            try? await Task.sleep(for: .seconds(length))
            guard !Task.isCancelled else { return }
            speaking = nil
        }
    }
}

/// One coach: the portrait, the name and how they sound.
private struct CoachCard: View {
    let coach: Coach
    let isSelected: Bool
    var isSpeaking = false
    let theme: BoardTheme
    let action: () -> Void

    private var accent: Color { theme.trainingAccent }

    /// How each voice sounds. Vera's is Karina, a smooth British narrator, since 2026-11-28
    /// (scripts/training/make_narration.py): change these words when a voice changes.
    private var voiceNote: String {
        coach == .leo ? "Warm, British" : "Smooth, British"
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                CoachAvatar(theme: theme, size: 56, tint: isSelected ? accent : nil, coach: coach)
                Text(coach.title)
                    .font(.display(.callout, weight: .semibold))
                    .foregroundStyle(.primary)
                HStack(spacing: 4) {
                    Image(systemName: "speaker.wave.2.fill")
                        .symbolEffect(.variableColor.iterative, options: .repeating, isActive: isSpeaking)
                        .foregroundStyle(isSpeaking ? AnyShapeStyle(theme.trainingFill) : AnyShapeStyle(.secondary))
                    Text(voiceNote)
                }
                .font(.app(.caption2, weight: .medium))
                .foregroundStyle(.secondary)
                .animation(Motion.change, value: isSpeaking)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(card)
            .overlay(alignment: .topTrailing) { check }
            .contentShape(Rectangle())
        }
        .buttonStyle(TrainingPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(coach.title). \(voiceNote) voice.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint("Picks \(coach.name) as your coach and plays a hello.")
    }

    /// The chosen coach's seal: a small gold coin with a check, set on the card's corner.
    @ViewBuilder private var check: some View {
        if isSelected {
            Image(systemName: "checkmark")
                .font(.system(size: 9.5, weight: .heavy))
                .foregroundStyle(theme.screenTone != nil ? Polish.onMetal : Color.black)
                .frame(width: 20, height: 20)
                .background { MainPillFill(gilded: theme.screenTone != nil, plain: theme.trainingAccent) }
                .clipShape(Circle())
                .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                .offset(x: -8, y: 8)
                .transition(.scale(scale: 0.4).combined(with: .opacity))
                .accessibilityHidden(true)
        }
    }

    private var card: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return GlassSurface(shape: shape)
            .overlay {
                if isSelected {
                    // A ring is a small solid shape: the fill gold, like the chosen piece set's ring.
                    shape.strokeBorder(theme.trainingFill, lineWidth: 1.5)
                }
            }
    }
}
