import LibraryModels
import SwiftUI

/// What the library weighs on disk, book by book, with a way to drop the heavy ones.
struct StorageView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let manager = AudiobookManager.shared
    @State private var report: StorageReport?
    @State private var pendingDelete: AudiobookModel?
    @State private var confirmingOrphanDelete = false
    /// Cached transcript windows; nil until counted.
    @State private var transcriptCount: Int?
    @State private var confirmingTranscriptDelete = false

    var body: some View {
        NavigationStack {
            List {
                if let report {
                    Section {
                        sizeRow(NSLocalizedString("Audio Files", comment: "Storage row: every book's audio"), report.booksBytes)
                        if report.otherBytes > 0 {
                            sizeRow(NSLocalizedString("Other Files", comment: "Storage row: library files no book uses"), report.otherBytes)
                            deleteButton(NSLocalizedString("Delete Other Files", comment: "Remove library files no book uses")) {
                                confirmingOrphanDelete = true
                            }
                            .disabled(manager.isImportRunning)
                        }
                    } header: {
                        Text(String(
                            format: NSLocalizedString("%@ used", comment: "Storage total header"),
                            report.totalBytes.formatted(.byteCount(style: .file))
                        ))
                    } footer: {
                        if report.otherBytes > 0 {
                            Text(NSLocalizedString(
                                "Other files are in the library folder but belong to no book: an interrupted import, or a book deleted on another device.",
                                comment: "Storage footer explaining orphan files"
                            ))
                        }
                    }
                    .cardRows()

                    if let transcriptCount, transcriptCount > 0 {
                        Section {
                            HStack {
                                Text(NSLocalizedString("Transcripts", comment: "Storage row: cached transcripts"))
                                Spacer()
                                Text(transcriptCount, format: .number)
                                    .foregroundStyle(Color.quietText)
                                    .monospacedDigit()
                            }
                            deleteButton(NSLocalizedString("Delete Transcripts", comment: "Remove every cached transcript")) {
                                confirmingTranscriptDelete = true
                            }
                        }
                        .cardRows()
                    }

                    Section(NSLocalizedString("By Book", comment: "Storage section: per-book sizes")) {
                        ForEach(report.books) { entry in
                            sizeRow(entry.title, entry.bytes)
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) { deleteAction(entry).tint(.red) }
                                .contextMenu { deleteAction(entry) }
                        }
                    }
                    .cardRows()
                } else {
                    ProgressView().frame(maxWidth: .infinity).listRowBackground(Color.clear)
                }
            }
            .navigationTitle(NSLocalizedString("Storage", comment: "Storage view title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(NSLocalizedString("Done", comment: "Done button")) { withHapticFeedback { dismiss() } }
                }
            }
            .task { await refresh() }
            .alert(
                NSLocalizedString("Delete Other Files", comment: "Remove library files no book uses"),
                isPresented: $confirmingOrphanDelete
            ) {
                Button(NSLocalizedString("Cancel", comment: "Cancel button"), role: .cancel) {}
                Button(NSLocalizedString("Delete", comment: "Delete button"), role: .destructive) {
                    deleteOrphans()
                }
            } message: {
                Text(String(
                    format: NSLocalizedString(
                        "%d files in the library folder that no book uses will be removed.",
                        comment: "Orphan cleanup confirmation"
                    ),
                    report?.orphans.count ?? 0
                ))
            }
            .alert(
                NSLocalizedString("Delete Transcripts", comment: "Remove every cached transcript"),
                isPresented: $confirmingTranscriptDelete
            ) {
                Button(NSLocalizedString("Cancel", comment: "Cancel button"), role: .cancel) {}
                Button(NSLocalizedString("Delete", comment: "Delete button"), role: .destructive) {
                    Task {
                        await transcriptStore()?.deleteAll()
                        HeardWords.forgetAll()
                        await refresh()
                    }
                }
            } message: {
                Text(String(
                    format: NSLocalizedString(
                        "%d transcripts will be removed. They are made again the next time they are opened.",
                        comment: "Transcript cleanup confirmation"
                    ),
                    transcriptCount ?? 0
                ))
            }
            .alert(
                NSLocalizedString("Delete Audiobook", comment: "Delete confirmation alert title"),
                isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                presenting: pendingDelete
            ) { audiobook in
                Button(NSLocalizedString("Cancel", comment: "Cancel button"), role: .cancel) {}
                Button(NSLocalizedString("Delete", comment: "Delete button"), role: .destructive) {
                    manager.deleteAudiobook(audiobook)
                    Task { await refresh() }
                }
            } message: { audiobook in
                Text(String(
                    format: NSLocalizedString(
                        "'%@', its progress and its bookmarks will be removed. This cannot be undone.",
                        comment: "Delete confirmation alert message"
                    ),
                    audiobook.title ?? AudiobookModel.unknownTitle
                ))
            }
        }
        .tintedSheet()
    }

    private func sizeRow(_ title: String, _ bytes: Int64) -> some View {
        RowOrColumn(columnSpacing: 2) {
            Text(title)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(bytes.formatted(.byteCount(style: .file)))
                .foregroundStyle(Color.quietText)
                .monospacedDigit()
                .layoutPriority(1)
        }
    }

    private func deleteButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(role: .destructive) { withHapticFeedback { action() } } label: {
            Text(title).foregroundStyle(Color.deleteRed)
        }
    }

    private func deleteAction(_ entry: StorageReport.Entry) -> some View {
        Button(role: .destructive) {
            pendingDelete = manager.audiobooks.first { $0.id == entry.id }
        } label: {
            Label(NSLocalizedString("Delete", comment: "Delete button"), systemImage: "trash")
        }
    }

    /// Only what was counted in the confirmation and still belongs to no book: an import may have
    /// put a file there, or iCloud brought the book of one, since the list was made. A running
    /// import's file has no book until the end.
    private func deleteOrphans() {
        guard let listed = report?.orphans, !manager.isImportRunning else { return }
        let current = Set(StorageUsage.orphans(
            in: AudiobookModel.libraryFolderURL,
            referenced: manager.audiobooks.compactMap(\.resolvedFileURL)
        ).map(\.lastPathComponent))
        for url in listed where current.contains(url.lastPathComponent) {
            try? FileManager.default.removeItem(at: url)
        }
        Task { await refresh() }
    }

    private func refresh() async {
        report = await StorageReport.build(for: manager.audiobooks)
        transcriptCount = await transcriptStore()?.count()
    }

    /// Its own context, off the main actor; reading `container` before the store loads traps.
    private func transcriptStore() -> TranscriptionStore? {
        let controller = SwiftDataController.shared
        return controller.isLoaded ? TranscriptionStore(modelContainer: controller.container) : nil
    }
}

/// Sizes gathered off the main actor. Models are not `Sendable`, so the walk takes plain values.
struct StorageReport: Sendable {
    struct Entry: Identifiable, Sendable {
        let id: UUID
        let title: String
        let bytes: Int64
    }

    /// Heaviest first.
    let books: [Entry]
    /// Top-level items in the library folder that no book points into.
    let orphans: [URL]
    let otherBytes: Int64

    var booksBytes: Int64 { books.reduce(0) { $0 + $1.bytes } }
    var totalBytes: Int64 { booksBytes + otherBytes }

    @MainActor
    static func build(for audiobooks: [AudiobookModel]) async -> StorageReport {
        let inputs = audiobooks.map { ($0.id, $0.title ?? AudiobookModel.unknownTitle, $0.resolvedFileURL) }
        let libraryURL = AudiobookModel.libraryFolderURL
        return await Task.detached(priority: .userInitiated) {
            var entries: [Entry] = []
            for (id, title, url) in inputs {
                guard let url else { continue }
                entries.append(Entry(id: id, title: title, bytes: StorageUsage.bytes(at: url)))
            }
            entries.sort { $0.bytes > $1.bytes }
            let orphans = StorageUsage.orphans(in: libraryURL, referenced: inputs.compactMap(\.2))
            return StorageReport(
                books: entries,
                orphans: orphans,
                otherBytes: orphans.reduce(0) { $0 + StorageUsage.bytes(at: $1) }
            )
        }.value
    }
}

enum StorageUsage {
    /// Top-level items of `folder` that none of `referenced` sits in or under.
    nonisolated static func orphans(in folder: URL, referenced: [URL]) -> [URL] {
        let root = folder.standardizedFileURL.path
        // A book's first path component under the library is the item that belongs to it.
        let owned = Set(referenced.compactMap { url -> String? in
            let path = url.standardizedFileURL.path
            guard path.hasPrefix(root + "/") else { return nil }
            return path.dropFirst(root.count + 1).split(separator: "/").first.map(String.init)
        })
        let items = (try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []
        return items.filter { !owned.contains($0.lastPathComponent) }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Bytes at a path: the file itself, or every file under a folder.
    nonisolated static func bytes(at url: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .fileSizeKey]
        guard let values = try? url.resourceValues(forKeys: keys) else { return 0 }
        guard values.isDirectory == true else { return Int64(values.fileSize ?? 0) }
        guard let files = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in files {
            total += Int64((try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
        }
        return total
    }
}
