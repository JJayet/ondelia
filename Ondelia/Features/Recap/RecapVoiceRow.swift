import AVFoundation
import SwiftUI

/// The voice that says the recaps, and how to get a better one: only the listener can download it, in the system's
/// Settings, and Siri's are not for apps.
struct RecapVoiceRow: View {
    @State private var voice: AVSpeechSynthesisVoice?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingsCard {
                SettingsRow(title: NSLocalizedString("Voice", comment: "Recap setting: who says it out loud")) {
                    Text(voice?.name ?? "").scaledFont(15).foregroundStyle(Color.quietText)
                }
                .accessibilityElement(children: .combine)
            }
            if voice?.quality == .default {
                Text(NSLocalizedString(
                    "For a more natural voice, download one marked Enhanced or Premium in Settings > Accessibility > Read & Speak > Voices. Ondelia will use it by itself. Apple keeps Siri’s voices for its own apps.",
                    comment: "Recap setting, under the voice. Use the names of the iOS settings"
                ))
                .scaledFont(13.5)
                .foregroundStyle(Color.quietText)
                .padding(.horizontal, 8)
            }
        }
        // Back from Settings, there may be a better one.
        .task(id: scenePhase) {
            if scenePhase == .active { voice = await RecapVoices.bestNow(for: ChapterNotes.language) }
        }
    }
}
