import LibraryModels
import Playback
import SwiftUI

/// An audiobook's page: what it is, how far in the listener is, and the ways in. The layout is
/// in BookDetailView+Page.swift, and either side of the Duo's fold in BookDetailView+Fold.swift.
struct BookDetailView: View {
    let audiobook: AudiobookModel
    let actions: BookActions

    @Environment(\.playerRouter) var playerRouter
    let audioManager = GlobalAudioManager.shared

    @State var showingChapters = false
    @State var showingBookmarks = false
    @State private var showingOptions = false
    @State private var pendingOption: (() -> Void)?
    /// No Hardcover link when the page opened: its row stays put when one is made.
    @State var wasUnlinked = false
    /// No audio here when the page opened: the download's row stays put once it is done.
    @State var wasRemote = false
    /// The cover and the title have scrolled by.
    @State var showsBarTitle = false
    /// The audiobook that was playing when this one took its place.
    @State var interrupted: AudiobookModel?
    @State var fileBytes: Int64?
    @State var seriesOptions: [HardcoverAPI.SeriesRef] = []
    @State var showingSeriesPicker = false
    /// The right half's tab around the iPhone Duo's fold (BookDetailView+Fold.swift).
    @State var foldTab = BookDetailTab.chapters

    var chapters: [ChapterModel] { audiobook.sortedChapters }

    var remaining: TimeInterval {
        audiobook.isFinished ? 0 : max(audiobook.duration - audiobook.latestPosition, 0)
    }

    var body: some View {
        // iPhone Duo around its fold (design 13): the sheet and its actions on the left, and
        // on the right what you look through, as tabs instead of sheets.
        FoldSplit {
            foldSheet
        } secondary: {
            foldTabs
        } fallback: {
            page
        }
        .background(BookBackdrop(audiobook: audiobook))
        // The blurb, genres, moods and content warnings come from Hardcover the first time this
        // screen is opened, and are stored on the link afterwards.
        .task { await HardcoverService.shared.refreshDetails(for: audiobook) }
        .task { await backfillNarrator() }
        .task(id: AudiobookManager.shared.isOnDevice(audiobook)) {
            guard let url = audiobook.resolvedFileURL else { return }
            fileBytes = await Task.detached { StorageUsage.bytes(at: url) }.value
        }
        .scrollContentBackground(.hidden)
        // The bar stays, transparent: hiding it also disables the swipe-back gesture. The
        // system back button reads as a glass circle over the artwork, so no custom one.
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(audiobook.title ?? AudiobookModel.unknownTitle)
                    .scaledFont(15, weight: .semibold)
                    .lineLimit(1)
                    .opacity(showsBarTitle ? 1 : 0)
                    .accessibilityHidden(!showsBarTitle)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    withHapticFeedback { showingOptions = true }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel(NSLocalizedString("More", comment: "Book actions menu"))
                .accessibilityIdentifier(AccessibilityIdentifiers.Library.bookActionsMenu)
            }
        }
        .sheet(isPresented: $showingOptions, onDismiss: runPendingOption) {
            BookOptionsSheet(audiobook: audiobook, downloadBytes: fileBytes, actions: actions, pending: $pendingOption)
        }
        .sheet(isPresented: $showingChapters) {
            BookContentsView(audiobook: audiobook, opensOn: .chapters).equatable()
        }
        .sheet(isPresented: $showingBookmarks) {
            BookContentsView(audiobook: audiobook, opensOn: .bookmarks).equatable()
        }
        .onAppear {
            wasUnlinked = audiobook.hardcover == nil
            wasRemote = !AudiobookManager.shared.hasFile(audiobook)
        }
    }

    private func runPendingOption() {
        pendingOption?()
        pendingOption = nil
    }

    var currentChapter: ChapterModel? {
        chapters.current(at: audiobook.latestPosition)
    }

    /// Books imported before narrators were read carry none. Read it from the first audio file
    /// when the screen opens; nothing to write when the file has no narrator tag either.
    /// ponytail: a book with no tag repeats this one asset load on every open.
    private func backfillNarrator() async {
        guard audiobook.narrator == nil, let url = audiobook.resolvedFileURL else { return }
        let tracks = await AudiobookPlayer.makeTracks(at: url, fallbackDuration: audiobook.duration)
        guard let first = tracks.first?.url,
              let narrator = await MetadataExtractor.extractMetadata(from: first).narrator else { return }
        audiobook.narrator = narrator
        AudiobookManager.shared.swiftDataController.save()
    }

    func chips(alignment: Alignment = .center) -> some View {
        HStack(spacing: 8) {
            DetailChip(text: audiobook.duration.hoursMinutesFormatted)

            if !chapters.isEmpty {
                DetailChip(
                    text: String(
                        format: NSLocalizedString("%d chapters", comment: "Chapter count chip"),
                        chapters.count
                    )
                )
            }

            if let link = audiobook.hardcover {
                // Tapping asks Hardcover which series the book is in, and offers a choice when
                // there are several: a shared universe or an omnibus can put it in the wrong one.
                Button {
                    Task { await openSeriesPicker() }
                } label: {
                    DetailChip(
                        text: [link.seriesName, link.volumeBadge].compactMap { $0 }.joined(separator: " ")
                            .ifEmpty("Hardcover"),
                        icon: "checkmark",
                        tint: .green
                    )
                }
                .buttonStyle(.plain)
                .accessibilityHint(NSLocalizedString("Choose the series", comment: "Hardcover chip hint"))
                .confirmationDialog(
                    NSLocalizedString("Series", comment: "Series picker title"),
                    isPresented: $showingSeriesPicker,
                    titleVisibility: .visible
                ) { seriesPickerButtons }
            }
        }
        .frame(maxWidth: .infinity, alignment: alignment)
    }

    // MARK: - Size and publication

    /// "743 MB · Published 15 March 2021", under the player card. Chips ran out of room for it.
    @ViewBuilder
    var metaLine: some View {
        let parts: [String] = [
            fileBytes.flatMap { $0 > 0 ? $0.formatted(.byteCount(style: .file)) : nil },
            audiobook.hardcover?.releaseDate.map {
                String(
                    format: NSLocalizedString("Published %@", comment: "Book detail: first publication date"),
                    $0.formatted(date: .long, time: .omitted)
                )
            }
        ].compactMap { $0 }
        let isScanned = CreditsScanMark.isShown(for: audiobook)
        if !parts.isEmpty || isScanned {
            HStack(spacing: 6) {
                if !parts.isEmpty {
                    Text(parts.joined(separator: " · "))
                        .scaledFont(12.5)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                CreditsScanMark(audiobook: audiobook, size: 11)
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Summary

    @ViewBuilder
    var summary: some View {
        if let text = audiobook.hardcover?.summary, !text.isEmpty {
            Text(text)
                .scaledFont(13.5)
                .lineSpacing(4)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 6)
                .padding(.top, 8)
        }
    }

    func play() {
        withHapticFeedback(.medium) {}
        audioManager.loadAudiobook(audiobook)
        audioManager.startPlaybackAfterOpeningBook()
        playerRouter?.present(audiobook)
    }
}

/// The pill row under a book's title: length, chapter count, Hardcover.
private struct DetailChip: View {
    let text: String
    var icon: String?
    var tint: Color?

    var body: some View {
        HStack(spacing: 5) {
            if let icon {
                Image(systemName: icon).font(.system(size: 10, weight: .bold))
            }
            Text(text)
        }
        .scaledFont(11.5, weight: .semibold)
        .foregroundStyle(tint ?? .secondary)
        .lineLimit(1)
        .padding(.horizontal, 12)
        .frame(minHeight: 28)
        .glassEffect(.regular, in: Capsule())
    }
}

private extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}
