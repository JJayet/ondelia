import LibraryModels
import SwiftUI

/// Everything about "Previously…": whether there is one, when it is offered, whether it starts by itself, and the
/// chapters to catch up with.
struct RecapSettingsView: View {
    @AppStorage(RecapPlan.daysKey) private var days = RecapPlan.defaultDays
    @AppStorage(RecapPlan.startsAloneKey) private var startsAlone = false
    private let notes = ChapterNotes.shared

    static var title: String { NSLocalizedString("Summary", comment: "Settings: the summaries of the chapters heard") }

    /// "After 7 days", for the row that opens this.
    static func name(of days: Int) -> String {
        days == 0
            ? NSLocalizedString("Off", comment: "Setting: the summaries are turned off")
            : String(format: NSLocalizedString("After %d days", comment: "Setting: when the recap is offered"), days)
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(closeIdentifier: AccessibilityIdentifiers.Recap.settingsCloseButton) {
                Text(Self.title).scaledFont(22, weight: .bold).accessibilityAddTraits(.isHeader)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    SettingsCard {
                        SettingsToggle(
                            title: NSLocalizedString("Summarize the Chapters You Hear", comment: "Setting: turns the summaries on and off"),
                            subtitle: NSLocalizedString(
                                "At the end of each one, Ondelia keeps a few lines.",
                                comment: "Settings: explains Summarize the Chapters You Hear"
                            ),
                            isOn: isOn
                        )
                        .accessibilityIdentifier(AccessibilityIdentifiers.Recap.settingsToggle)
                    }
                    if days > 0 {
                        if notes.canWrite {
                            controls
                        } else {
                            Text(RecapFailure.unavailable.message).scaledFont(15.5).padding(.horizontal, 8)
                            writer
                        }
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

    private var isOn: Binding<Bool> {
        Binding { days > 0 } set: { isOn in
            days = isOn ? RecapPlan.defaultDays : 0
            if !isOn { notes.stop() }
        }
    }

    private var writer: some View {
        SettingsCard {
            ChatGPTPicker(
                title: NSLocalizedString("Who Writes the Summaries", comment: "Recap setting: this device, or the listener's ChatGPT"),
                use: .recap
            )
            // Said here, and not over again under everything that is written.
            Text(NSLocalizedString(
                "Summaries, plotlines and answers are written by AI, which can make mistakes. They say nothing about what comes next.",
                comment: "Settings: under who writes the summaries"
            ))
            .scaledFont(12)
            .foregroundStyle(Color.quietText)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.bottom, 14)
        }
    }

    @ViewBuilder
    private var controls: some View {
        SettingsSection(title: NSLocalizedString("Offer a Summary After", comment: "Settings: how many days away")) {
            Picker(
                NSLocalizedString("Offer a Summary After", comment: "Settings: how many days away"), selection: $days
            ) {
                ForEach(RecapPlan.daysChoices, id: \.self) { choice in
                    Text(String(format: NSLocalizedString("%d days", comment: "Days count"), choice)).tag(choice)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(14)
        }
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
