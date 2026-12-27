import LibraryModels
import SwiftUI

/// Everything about "Previously…": when it is offered, whether it starts by itself, and the chapters to
/// catch up with.
struct RecapSettingsView: View {
    @AppStorage(RecapPlan.daysKey) private var days = RecapPlan.defaultDays
    @AppStorage(RecapPlan.startsAloneKey) private var startsAlone = false
    private let notes = ChapterNotes.shared

    /// "After 7 days", for the row that opens this.
    static func name(of days: Int) -> String {
        days == 0
            ? NSLocalizedString("Never", comment: "Setting: the recap is not offered")
            : String(format: NSLocalizedString("After %d days", comment: "Setting: when the recap is offered"), days)
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(closeIdentifier: AccessibilityIdentifiers.Recap.settingsCloseButton) {
                Text(RecapButton.title).scaledFont(22, weight: .bold).accessibilityAddTraits(.isHeader)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text(introduction)
                    .scaledFont(15)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)

                    if notes.canWrite {
                        controls
                    } else {
                        Text(RecapFailure.unavailable.message).scaledFont(15.5).padding(.horizontal, 8)
                        writer
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
            }
        }
        .tintedSheet()
        .presentationDetents([.medium, .large])
    }

    private var introduction: String {
        ChatGPTAccount.shared.answers(for: .recap)
            ? NSLocalizedString(
                "At the end of each chapter, Ondelia keeps a few lines about it. The audio stays on this device, the text goes through ChatGPT.",
                comment: "Settings: what the recap is, when ChatGPT writes it"
            )
            : NSLocalizedString(
                "At the end of each chapter, Ondelia keeps a few lines about it. It is all done on this device.",
                comment: "Settings: what the recap is"
            )
    }

    private var writer: some View {
        SettingsCard {
            ChatGPTPicker(
                title: NSLocalizedString("Who Writes the Summaries", comment: "Recap setting: this device, or the listener's ChatGPT"),
                use: .recap
            )
        }
    }

    @ViewBuilder
    private var controls: some View {
        SettingsSection(title: NSLocalizedString("Offer a Recap After", comment: "Settings: how many days away")) {
            Picker(
                NSLocalizedString("Offer a Recap After", comment: "Settings: how many days away"), selection: $days
            ) {
                ForEach(RecapPlan.daysChoices, id: \.self) { choice in
                    Text(choice == 0
                        ? Self.name(of: 0)
                        : String(format: NSLocalizedString("%d days", comment: "Days count"), choice)).tag(choice)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(14)
        }
        if days > 0 {
            SettingsCard {
                // Off by default: a voice nobody asked for is a surprise.
                SettingsToggle(
                    title: NSLocalizedString("Start It on Its Own", comment: "Setting: a play from headphones begins with the recap"),
                    subtitle: NSLocalizedString(
                        "With headphones, in the car or from the lock screen.",
                        comment: "Settings: explains Start It on Its Own"
                    ),
                    isOn: $startsAlone
                )
            }
            RecapVoiceRow()
            writer
            if let audiobook = GlobalAudioManager.shared.currentAudiobook {
                NotesToPrepare(audiobook: audiobook, showsTitle: true)
            }
        }
    }
}
