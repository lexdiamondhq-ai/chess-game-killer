import SwiftUI

/// The victory film itself (see `VictoryStory`), full screen with Beatrice's voice, the music and
/// her words already in it. Skip sits small in the corner, as on every film in the app; at its
/// end the film gives way to the game summary (or the Trophy Hall, when watched again there).
struct VictorySceneView: View {
    let story: VictoryStory
    let done: () -> Void

    init(beaten: MatchController.Level, done: @escaping () -> Void) {
        story = VictoryStory.after(beaten)
        self.done = done
    }

    var body: some View {
        LearnFilmView(url: story.filmURL, soundOwner: .victoryScene, skipLabel: "Skip the scene", done: done)
    }
}
