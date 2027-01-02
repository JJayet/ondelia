import LibraryModels
import Playback
import SwiftUI

/// An audiobook's page: what it is, how far in the listener is, and the ways in. The layouts are
/// in BookDetailView+Page.swift, the rows in BookDetailView+Rows.swift.
struct BookDetailView: View {
    let audiobook: AudiobookModel
    let actions: BookActions

    @Environment(\.playerRouter) var playerRouter
    let audioManager = GlobalAudioManager.shared

    @State var showingChapters = false
    @State var showingBookmarks = false
    @State private var showingRecap = false
    /// The voice starts with the page of the story so far.
    @State private var recapSpeaks = true
    @AppStorage(RecapPlan.daysKey) var recapDays = RecapPlan.defaultDays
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
    /// Why there is no series to choose from.
    @State var seriesProblem: String?
    @Environment(\.isShortScreen) var isShortScreen

    var chapters: [ChapterModel] { audiobook.sortedChapters }

    var body: some View {
        layouts
        .background(BookBackdrop(audiobook: audiobook))
        // The blurb, genres, moods and content warnings come from Hardcover the first time this
        // screen is opened, and are stored on the link afterwards.
        .task {
            await PageFlights.shared.landed()
            await HardcoverService.shared.refreshDetails(for: audiobook)
        }
        .task {
            await PageFlights.shared.landed()
            await backfillNarrator()
        }
        .task {
            await PageFlights.shared.landed()
            await ChapterNotes.shared.prepareRecap(of: audiobook)
        }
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
        .navigationDestination(isPresented: $showingRecap) { RecapPage(audiobook: audiobook, speaks: recapSpeaks) }
        .onAppear {
            wasUnlinked = audiobook.hardcover == nil
            wasRemote = !AudiobookManager.shared.hasFile(audiobook)
        }
    }

    func openRecap(speaking: Bool) {
        PageFlights.shared.open(.recap(audiobook.id))
        recapSpeaks = speaking
        showingRecap = true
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
}
