import LibraryModels
import SwiftUI

/// "The Story So Far": the notes on the chapters heard, for those who would rather read.
struct ChapterNotesView: View {
    let audiobook: AudiobookModel
    private let service = ChapterNotes.shared

    private struct Entry: Identifiable {
        let chapter: RecapChapter
        let text: String
        var id: TimeInterval { chapter.id }
    }

    /// The last chapter heard first.
    private var entries: [Entry] {
        let notes = service.notes(for: audiobook.id)
        let fixes = service.fixes(for: audiobook.id)
        return ChapterNotes.heard(in: audiobook).reversed().compactMap { chapter in
            RecapPlan.note(on: chapter, in: notes).map { Entry(chapter: chapter, text: fixes.applied(to: $0.text)) }
        }
    }

    var body: some View {
        let entries = entries
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(Self.title)
                    .scaledFont(28, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
                Text(NSLocalizedString(
                    "A few lines for each chapter you heard. Nothing about what comes next.",
                    comment: "Under the title of the chapter notes"
                ))
                .scaledFont(15)
                .foregroundStyle(.secondary)
                .padding(.top, 8)
                NotesToPrepare(audiobook: audiobook).padding(.top, 18)
                if entries.contains(where: { !$0.text.isEmpty }) {
                    NameFixer(audiobookID: audiobook.id, notes: entries.map(\.text)).padding(.top, 8)
                }
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(entries) { line($0) }
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 40)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background(BookBackdrop(audiobook: audiobook))
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
    }

    static var title: String {
        NSLocalizedString("The Story So Far", comment: "The page with a few lines on each chapter heard")
    }

    private func line(_ entry: Entry) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(verbatim: "\(entry.chapter.number)")
                .scaledFont(15.5)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(minWidth: 24, alignment: .leading)
            VStack(alignment: .leading, spacing: 5) {
                Text(entry.chapter.title).scaledFont(15.5, weight: .semibold)
                Text(entry.text.isEmpty
                    ? NSLocalizedString("No summary for this chapter.", comment: "Chapter notes: it could not be written")
                    : entry.text)
                    .scaledFont(15)
                    .lineSpacing(3)
                    .foregroundStyle(entry.text.isEmpty ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary.opacity(0.88)))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 15)
        .overlay(alignment: .bottom) { RowHairline() }
        .accessibilityElement(children: .combine)
    }
}

/// "Correct a Name": the transcript misheard one, and it is put right in every note.
private struct NameFixer: View {
    let audiobookID: UUID
    let notes: [String]
    @State private var isOpen = false
    @State private var names: [String] = []
    @State private var heard: String?
    @State private var written = ""
    @FocusState private var isTyping: Bool

    var body: some View {
        if isOpen {
            VStack(alignment: .leading, spacing: 12) {
                if let heard {
                    Text(String(
                        format: NSLocalizedString("Heard “%@”. The right name:", comment: "Chapter notes: over the field to correct a name"),
                        heard
                    ))
                    .scaledFont(14)
                    .foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        TextField(heard, text: $written)
                            .scaledFont(16)
                            .focused($isTyping)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .onSubmit(fix)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(.primary.opacity(0.08), in: .rect(cornerRadius: 14, style: .continuous))
                            .accessibilityIdentifier(AccessibilityIdentifiers.Recap.nameField)
                        Button(NSLocalizedString("Correct", comment: "Chapter notes: put a name right everywhere"), action: fix)
                            .buttonStyle(.capsule(height: 44))
                            .fixedSize()
                            .disabled(written.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                } else {
                    Text(names.isEmpty
                        ? NSLocalizedString("No name was found in these notes.", comment: "Chapter notes: nothing to correct")
                        : NSLocalizedString("Which one?", comment: "Chapter notes: over the names to choose from"))
                        .scaledFont(14)
                        .foregroundStyle(.secondary)
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(names, id: \.self) { name in
                                Button(name) {
                                    withHapticFeedback {
                                        (heard, written) = (name, name)
                                        isTyping = true
                                    }
                                }
                                .buttonStyle(.capsule(.quiet, height: 40))
                                .fixedSize()
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }
            }
            .padding(16)
            .card(cornerRadius: 20)
            .overlay(alignment: .topTrailing) {
                Button {
                    withHapticFeedback { close() }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(NSLocalizedString("Close", comment: "Close button"))
            }
            .padding(.vertical, 6)
        } else {
            Button(NSLocalizedString("Correct a Name", comment: "Chapter notes: the transcript misheard one")) {
                withHapticFeedback {
                    Task {
                        names = await RecapNames.names(in: notes)
                        isOpen = true
                    }
                }
            }
            .buttonStyle(.plain)
            .scaledFont(14.5, weight: .semibold)
            .accentText()
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .accessibilityIdentifier(AccessibilityIdentifiers.Recap.fixNameButton)
        }
    }

    private func fix() {
        guard let heard else { return }
        withHapticFeedback { ChapterNotes.shared.fix(heard, as: written, in: audiobookID) }
        close()
    }

    private func close() {
        (isOpen, heard, written, isTyping) = (false, nil, "", false)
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
                    ProgressLine(value: Double(progress.done) / Double(max(progress.total, 1)), height: 5).padding(.top, 10)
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
