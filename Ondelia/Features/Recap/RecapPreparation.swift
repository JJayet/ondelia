import LibraryModels
import SwiftUI

/// The page, before there is anything to tell: chapters were heard before Ondelia took notes, and getting them ready
/// takes a while. It goes on without the page.
struct RecapPreparation: View {
    let audiobook: AudiobookModel
    private let service = ChapterNotes.shared

    private var progress: ChapterNotes.Progress? {
        service.isPreparing(audiobook.id) ? service.progress.flatMap { $0.audiobookID == audiobook.id ? $0 : nil } : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 0)
            Text(title)
                .scaledFont(29, weight: .bold)
                .monospacedDigit()
                .contentTransition(.numericText())
                .accessibilityAddTraits(.isHeader)
            Text(explanation)
                .scaledFont(16.5)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
                .padding(.bottom, 24)
            if let progress {
                ProgressLine(value: progress.fraction, height: 7)
                Button(NSLocalizedString("Stop", comment: "Stop what is in progress")) {
                    withHapticFeedback { service.stop() }
                }
                .buttonStyle(.capsule(.quiet, height: 48))
                .padding(.top, 24)
            } else if service.canWrite, !service.unwritten(in: audiobook).isEmpty {
                Button(NSLocalizedString("Prepare the Summary", comment: "Write the notes on the chapters already heard")) {
                    withHapticFeedback(.medium) { service.prepare(audiobook) }
                }
                .buttonStyle(.capsule())
                .accessibilityIdentifier(AccessibilityIdentifiers.Recap.prepareButton)
            }
            Spacer(minLength: 0)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.easeInOut(duration: 0.3), value: progress)
    }

    private var title: String {
        if let progress {
            return String(
                format: NSLocalizedString("Chapter %d of %d", comment: "Writing the notes on the chapters heard"),
                min(progress.done + 1, progress.total), progress.total
            )
        }
        return String(
            format: NSLocalizedString("%d chapters to sum up", comment: "The story so far: chapters without notes yet"),
            service.unwritten(in: audiobook).count
        )
    }

    private var explanation: String {
        if progress != nil {
            return NSLocalizedString(
                "You can go back to your book, or leave the app: this goes on by itself.", comment: "While the notes on the chapters heard are written"
            )
        }
        if let problem = service.problem { return problem.message }
        return String(
            format: NSLocalizedString(
                "You heard them before Ondelia took notes. It takes about %d minutes, preferably while charging. After that, it takes them as you listen.",
                comment: "The story so far: why it is not ready"
            ),
            RecapPlan.minutes(for: service.unwritten(in: audiobook))
        )
    }
}

/// The chapters heard before there were notes, done in one go when the listener asks: a button, then how
/// far it is.
struct NotesToPrepare: View {
    let audiobook: AudiobookModel
    /// The title of the audiobook, where nothing else says which it is.
    var showsTitle = false
    private let service = ChapterNotes.shared

    private var progress: ChapterNotes.Progress? {
        service.progress.flatMap { $0.audiobookID == audiobook.id ? $0 : nil }
    }

    var body: some View {
        let unwritten = service.unwritten(in: audiobook)
        if progress != nil || !unwritten.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                if showsTitle {
                    Text(audiobook.title ?? AudiobookModel.unknownTitle)
                        .scaledFont(13, weight: .semibold)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title(unwritten)).scaledFont(16, weight: .semibold).monospacedDigit()
                        Text(subtitle(unwritten)).scaledFont(13.5).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if progress != nil {
                        Button(NSLocalizedString("Stop", comment: "Stop what is in progress")) {
                            withHapticFeedback { service.stop() }
                        }
                        .buttonStyle(.capsule(.quiet, height: 44))
                        .fixedSize()
                    } else {
                        Button(NSLocalizedString("Prepare", comment: "Write the notes on the chapters already heard")) {
                            withHapticFeedback { service.prepare(audiobook) }
                        }
                        .buttonStyle(.capsule(height: 44))
                        .fixedSize()
                        .accessibilityIdentifier(AccessibilityIdentifiers.Recap.prepareButton)
                    }
                }
                if let progress {
                    ProgressLine(value: progress.fraction, height: 5)
                        .animation(.easeInOut(duration: 0.4), value: progress.fraction)
                        .padding(.top, 10)
                }
            }
            .padding(16)
            .card(cornerRadius: 20)
        }
    }

    private func title(_ unwritten: [RecapChapter]) -> String {
        if let progress {
            return String(
                format: NSLocalizedString("Chapter %d of %d", comment: "Writing the notes on the chapters heard"),
                min(progress.done + 1, progress.total), progress.total
            )
        }
        return String(
            format: NSLocalizedString("%d chapters already heard", comment: "Chapters without notes yet"), unwritten.count
        )
    }

    private func subtitle(_ unwritten: [RecapChapter]) -> String {
        if progress != nil {
            return NSLocalizedString("You can go on listening.", comment: "While notes are being written")
        }
        if let problem = service.problem { return problem.message }
        return String(
            format: NSLocalizedString(
                "Takes about %d minutes, preferably while charging.",
                comment: "Writing the notes on the chapters already heard"
            ),
            RecapPlan.minutes(for: unwritten)
        )
    }
}
