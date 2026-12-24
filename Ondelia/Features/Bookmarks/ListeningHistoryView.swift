import LibraryModels
import SwiftUI

/// When and where the listener was in an audiobook, to go back to a place they remember hearing:
/// after falling asleep, mostly.
struct ListeningHistoryView: View {
    let audiobook: AudiobookModel
    let onSeek: (TimeInterval) -> Void

    var body: some View {
        let stretches = ListeningStretch.all(of: audiobook.id, in: ReadingStatistics.shared.sessions)
        let chapters = audiobook.sortedChapters
        if stretches.isEmpty {
            ContentUnavailableView(
                NSLocalizedString("No listening history yet", comment: "Listening history: empty state title"),
                systemImage: "clock.arrow.circlepath",
                description: Text(NSLocalizedString(
                    "Each time you listen, where you started and stopped appears here.",
                    comment: "Listening history: empty state explanation"
                ))
            )
        } else {
            List(stretches) { stretch in
                Section {
                    place(
                        NSLocalizedString("Started", comment: "Listening history: where a session began"),
                        systemImage: "play", at: stretch.start, in: chapters
                    )
                    place(
                        NSLocalizedString("Stopped", comment: "Listening history: where a session ended"),
                        systemImage: "pause", at: stretch.end, in: chapters
                    )
                } header: {
                    HStack {
                        Text(stretch.date, format: .dateTime.weekday().day().month().hour().minute())
                        Spacer()
                        Text(stretch.seconds < 60 ? stretch.seconds.clockFormatted : stretch.seconds.hoursMinutesFormatted)
                    }
                }
            }
        }
    }

    private func place(_ title: String, systemImage: String, at time: TimeInterval, in chapters: [ChapterModel]) -> some View {
        Button {
            withHapticFeedback { onSeek(time) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: systemImage).foregroundStyle(.tint).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    if let chapter = chapters.current(at: time) {
                        Text(chapter.displayTitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer()
                Text(time.clockFormatted).monospacedDigit().foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(NSLocalizedString("Goes back to this place", comment: "Listening history: what tapping a place does"))
    }
}
