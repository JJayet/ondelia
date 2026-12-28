import LibraryModels
import SwiftUI

/// "Previously…": the story so far, told and written, what it leaves open, who is in it, and the notes on each chapter.
struct RecapPage: View {
    enum Tab: Int, Hashable { case story, plot, people, chapters }
    enum Place {
        /// The listener opened it from the audiobook's own.
        case page
        /// It came up for the voice.
        case cover
        /// The listener opened it over the player, which waits behind it.
        case player
    }

    let audiobook: AudiobookModel
    /// The voice starts with the page.
    var speaks = true
    let place: Place
    /// The questions open with the page.
    private var asks = false
    @State private var hasAsked = false
    var isCover: Bool { place == .cover }

    @State var tab = Tab.story
    /// Where the tab shown came from: see `slidesIn(from:)`.
    @State var side: CGFloat?
    @State var length: RecapLength
    /// The chapter whose note the listener asked to see.
    @State var chapter: Int?
    /// The plotline they asked to see.
    @State var plotline: Int?
    @State var showsQuestion = false
    @State var showsSettings = false
    @State var questions: RecapQuestions
    @State var hasSpoken = false
    @State var failure: RecapFailure?
    @State var opened = Date.now
    /// The keyboard is up, for a name.
    @State var isTyping = false
    /// The buttons are over the page, where its title goes.
    @State var isUnderBar = true
    @Environment(\.playerRouter) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isFoldSplit) private var isFoldSplit
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let player = RecapPlayer.shared
    let notes = ChapterNotes.shared

    init(
        audiobook: AudiobookModel, length: RecapLength = .brief, speaks: Bool = true, place: Place = .page
    ) {
        (self.audiobook, self.speaks, self.place) = (audiobook, speaks, place)
        _length = State(initialValue: length)
        _questions = State(initialValue: RecapQuestions(about: audiobook))
    }

    /// Over the player. Whoever lost track is told at once; the others came to look.
    init(audiobook: AudiobookModel, opensOn entry: RecapEntry) {
        self.init(audiobook: audiobook, length: entry == .lately ? .lately : .brief, speaks: entry == .lately, place: .player)
        asks = entry == .question
        _tab = State(initialValue: entry == .plot ? .plot : entry == .people ? .people : .story)
    }

    var isPhone: Bool { horizontalSizeClass != .regular && !isFoldSplit }
    /// Until then, the page is about getting it ready. The last five minutes need no notes.
    var isReady: Bool { length == .lately || hasNotes }
    var hasNotes: Bool {
        notes.told(.brief, of: audiobook) != nil || notes.isUpToDate(on: audiobook)
            || notes.isCatchingUp(on: audiobook)
    }

    var body: some View {
        FoldSplit(showsMiniPlayer: false) {
            sleeve(coverSize: 230).padding(.horizontal, 24)
        } secondary: {
            content(margin: 24)
        } fallback: {
            WideColumns(leading: 340, spacing: 56) { width in
                sleeve(coverSize: min(290, width - 30))
            } secondary: {
                content(margin: 8)
            } narrow: {
                narrow
            }
        }
        .background(BookBackdrop(audiobook: audiobook))
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar { buttons }
        .toolbar(isPhone ? .hidden : .automatic, for: .tabBar)
        .sheet(isPresented: $showsQuestion) {
            RecapQuestionSheet(audiobook: audiobook, questions: questions) { show(.chapters, at: $0) }
        }
        .sheet(isPresented: $showsSettings) { RecapSettingsView() }
        .task(id: Need(length: length, isReady: isReady)) { await write() }
        .task(id: hasNotes) {
            // Without notes there is nothing to answer from yet.
            guard asks, hasNotes, !hasAsked else { return }
            // Once the page is there.
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            (hasAsked, showsQuestion) = (true, true)
        }
        // Locked, the audiobook follows at once: nobody sees the end, and the system would not wait.
        .onChange(of: scenePhase, initial: true) { _, phase in player.isOnScreen = phase == .active }
        .onDisappear(perform: leave)
        // They waited for it, and may be doing something else by the time it is there.
        .onChange(of: notes.isPreparing(audiobook.id)) { _, isPreparing in if isPreparing { hasSpoken = true } }
        .onChange(of: tab != .story || showsQuestion || showsSettings, initial: true) { _, isHeld in player.isHeld = isHeld }
        .onChange(of: player.wentOn) { _, wentOn in if wentOn, !isCover { showPlayer(closing: true) } }
        .accessibilityAction(.escape) { if isCover { player.end() } else { dismiss() } }
    }

    // MARK: - What it needs

    private struct Need: Equatable {
        let length: RecapLength
        let isReady: Bool
    }

    /// Has what is shown written, and the voice start with the page.
    private func write() async {
        if tab != .story || !speaks { await PageFlights.shared.landed() }
        failure = nil
        notes.findKept(of: audiobook)
        notes.findPlot(of: audiobook)
        notes.mind()?.warmUp()
        if length != .lately, !notes.isUpToDate(on: audiobook), !notes.isPreparing(audiobook.id) { await notes.catchUp(on: audiobook) }
        guard !Task.isCancelled, notes.isInLibrary(audiobook.id), isReady else { return }
        if speaks, !hasSpoken, !player.isActive(for: audiobook) {
            hasSpoken = true
            async let isTold: Void = tell()
            // The page is there first.
            let left = 0.5 + opened.timeIntervalSinceNow
            if left > 0 { try? await Task.sleep(for: .seconds(left)) }
            if !Task.isCancelled, !player.isHeld { player.start(audiobook, length, inPage: !isCover) }
            await isTold
        } else {
            await tell()
        }
    }

    private func tell() async {
        do {
            _ = try await notes.tell(length, of: audiobook)
        } catch is CancellationError {
        } catch {
            if !Task.isCancelled, notes.told(length, of: audiobook) == nil { failure = error as? RecapFailure ?? .unwritable }
        }
    }

    private func leave() {
        player.isOnScreen = false
        player.isHeld = false
        questions.stop()
        if player.isInPage, player.isActive(for: audiobook) { player.end() }
    }

    // MARK: - Going places

    func close() { dismiss() }

    /// `number` is that of a chapter or of a plotline.
    func show(_ next: Tab, at number: Int? = nil) {
        (chapter, plotline) = (next == .chapters ? number : nil, next == .plot ? number : nil)
        guard next != tab else { return }
        side = next.rawValue > tab.rawValue ? 1 : -1
        tab = next
    }

    func change(to next: RecapLength) {
        guard next != length else { return }
        let wasSpeaking = player.isActive(for: audiobook) && player.state == .speaking
        length = next
        // The screen that came up for the voice goes with it.
        if wasSpeaking || isCover { player.start(audiobook, next, inPage: !isCover) } else { player.end() }
    }

    func ask(_ question: String? = nil) {
        player.pause()
        if let question { questions.ask(question) }
        showsQuestion = true
    }

    /// The audiobook goes on, in its player.
    func resume() {
        if player.isActive(for: audiobook) {
            player.goOnWithBook()
        } else {
            let audio = GlobalAudioManager.shared
            audio.loadAudiobook(audiobook)
            audio.startPlaybackAfterOpeningBook()
            showPlayer(closing: true)
        }
    }

    func listen(to chapter: RecapChapter) {
        player.end()
        let audio = GlobalAudioManager.shared
        audio.loadAudiobook(audiobook)
        audio.seek(to: chapter.range.lowerBound)
        audio.startPlaybackAfterOpeningBook()
        showPlayer(closing: false)
    }

    private func showPlayer(closing: Bool) {
        // It is right behind.
        guard place != .player else { return dismiss() }
        router?.present(audiobook)
        guard closing else { return }
        Task {
            // Once the player is over it.
            try? await Task.sleep(for: .milliseconds(760))
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { dismiss() }
        }
    }
}
