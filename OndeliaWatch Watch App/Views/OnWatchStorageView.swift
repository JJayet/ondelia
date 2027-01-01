import LibraryModels
import SwiftData
import SwiftUI

/// What the watch actually holds, chapter by chapter, with the only two ways to get rid of it:
/// swipe one away, or clear the lot.
struct OnWatchStorageView: View {
    @Query private var audiobooks: [AudiobookModel]
    @State private var isConfirmingClear = false

    private var transfers: WatchTransferState { .shared }
    private var sync: PhoneSyncService { .shared }

    var body: some View {
        let books = booksWithContent
        let bytes = sync.bytesOnDisk()
        List {
            if books.isEmpty {
                Text(String(localized: "Nothing on the watch"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ForEach(books, id: \.id) { book in
                Section(book.displayTitle) {
                    ForEach(entries(of: book), id: \.number) { entry in
                        row(book: book, entry: entry)
                            .swipeActions {
                                Button(String(localized: "Delete"), role: .destructive) {
                                    sync.deleteChapter(bookID: book.id, number: entry.number)
                                }
                            }
                    }
                }
            }
            if !books.isEmpty || bytes > 0 {
                Section(String(localized: "\(bytes.fileSizeFormatted) used")) {
                    Button(String(localized: "Clear Watch"), role: .destructive) { isConfirmingClear = true }
                }
            }
        }
        .navigationTitle(Text(String(localized: "On the watch")))
        .confirmationDialog(
            String(localized: "Clear the watch?"), isPresented: $isConfirmingClear, titleVisibility: .visible
        ) {
            Button(String(localized: "Clear Watch"), role: .destructive) { sync.clearAll() }
            Button(String(localized: "Cancel"), role: .cancel) {}
        } message: {
            Text(String(localized: "Every chapter is deleted from this watch. What is on the iPhone stays there."))
        }
    }

    // MARK: - Rows

    private struct Entry {
        let number: Int
        let title: String
        let length: TimeInterval
        let state: ChapterTransferState
    }

    private var booksWithContent: [AudiobookModel] {
        audiobooks.filter { !entries(of: $0).isEmpty }
    }

    private func entries(of book: AudiobookModel) -> [Entry] {
        book.sortedChapters.compactMap { chapter in
            let number = Int(chapter.chapterNumber)
            let state = transfers.state(bookID: book.id, chapter: number)
            guard state != .missing else { return nil }
            return Entry(
                number: number,
                title: chapter.ownTitle ?? "\(String(localized: "Ch.")) \(number)",
                length: max(chapter.endTime - chapter.startTime, 0),
                state: state
            )
        }
    }

    private func row(book: AudiobookModel, entry: Entry) -> some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(entry.title) · \(entry.length.hoursMinutesFormatted)")
                    .font(.footnote)
                    .lineLimit(2)
                statusLine(entry)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if entry.state.isReady {
                Button {
                    Task {
                        await WatchAudioManager.shared.load(book)
                        WatchAudioManager.shared.playChapter(number: entry.number)
                    }
                } label: {
                    Image(systemName: "play.fill")
                        .font(.caption)
                        .frame(width: 38, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Listen to \(entry.title)"))
            }
        }
    }

    @ViewBuilder
    private func statusLine(_ entry: Entry) -> some View {
        switch entry.state {
        case .ready(let bytes):
            Text("\(String(localized: "ready")) · \(bytes.fileSizeFormatted)")
                .font(.caption2)
                .foregroundStyle(.secondary)
        case .receiving(let fraction):
            VStack(alignment: .leading, spacing: 2) {
                ProgressView(value: fraction)
                Text("\(String(localized: "sending from iPhone")) · \(fraction.percentFormatted)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        case .queued, .missing:
            Text(String(localized: "waiting"))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}
