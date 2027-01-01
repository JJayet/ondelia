import LibraryModels
import SwiftUI
import TipKit

// MARK: - The phone's player (design 17h and 17i)
//
// Over the cover, the audiobook and all the time left in it; under it, the chapter and its own.
// The controls sit under the thumb. The slot below the last row is always there, so what comes
// and goes in it (credits to skip, a jump to undo, the next audiobook) moves nothing.
extension PlayerView {
    var compactLayout: some View {
        VStack(spacing: 0) {
            compactHeader.fadesInFlight(with: playerRouter?.morph)
            VStack(spacing: 0) {
                flexibleCover(readingMiddle: -34).padding(.top, 12)
                chapterRow(opensList: true)
                    .padding(.top, 18)
                    .fadesInFlight(0, with: playerRouter?.morph)
                    .opacity(readsAlong ? 0 : 1)
                    .offset(y: readsAlong ? 16 : 0)
                    .allowsHitTesting(!readsAlong)
                    .accessibilityHidden(readsAlong)
            }
            .background { readAlong }
            .overlay(alignment: .bottomLeading) { readAlongTip }
            // The cover goes up into the header.
            .zIndex(1)

            ChapterScrubber(chapters: chapters)
                .padding(.horizontal, 12)
                .padding(.top, 22)
                .fadesInFlight(1, with: playerRouter?.morph)

            transport(playSize: 94)
                .padding(.horizontal, 34)
                .padding(.top, 20)
                .fadesInFlight(2, with: playerRouter?.morph)
            actions(hasPanel: false).padding(.top, 14).fadesInFlight(3, with: playerRouter?.morph)
            PlayerSlot(audiobook: audiobook).padding(.top, 4).fadesInFlight(4, with: playerRouter?.morph)
            playerTips
            Spacer(minLength: 8).layoutPriority(-2)
        }
        .frame(maxWidth: 520)
    }

    // MARK: Header

    private var compactHeader: some View {
        HStack(spacing: 8) {
            Button {
                withHapticFeedback { closePlayer() }
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 19, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(NSLocalizedString("Close Player", comment: "Close player accessibility label"))
            .accessibilityShowsLargeContentViewer {
                Label(NSLocalizedString("Close Player", comment: "Close player accessibility label"), systemImage: "chevron.down")
            }
            .accessibilityIdentifier(AccessibilityIdentifiers.Player.closeButton)

            titleAndTimeLeft

            // As wide as the close button, so the title stays centred; the cover's place while reading.
            Color.clear
                .overlay { RecapMenu(audiobook: audiobook, onOpen: openRecap).equatable() }
                .frame(width: 44, height: 44)
                .opacity(readsAlong ? 0 : 1)
                .allowsHitTesting(!readsAlong)
                .accessibilityHidden(readsAlong)
        }
        .padding(.top, 4)
    }

    var titleAndTimeLeft: some View {
        VStack(spacing: 2) {
            PlayerTitle(title: audiobook.title).flies(.title, on: .player, with: playerRouter?.morph)
            AtPlayhead { time in
                Text(audioManager.playbackNotice ?? audioManager.timeLeft(at: time).timeLeftLabel)
            }
            .scaledFont(13)
            .monospacedDigit()
            .foregroundStyle(Color.quietText)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    // MARK: Cover

    /// As large as the width allows, up to `maxSide`, and the first thing to shrink on a short screen.
    /// Reading along, it is small, at the top right: `readingMiddle` below the top of its place.
    func flexibleCover(maxSide: CGFloat = .infinity, readingMiddle: CGFloat? = nil) -> some View {
        GeometryReader { geometry in
            let side = max(min(geometry.size.width - 36, geometry.size.height, maxSide), 0)
            flyingCover(side: side, readingOffset: readingMiddle.map {
                CGSize(width: geometry.size.width / 2 - 22, height: $0 - geometry.size.height / 2)
            })
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minHeight: 90, maxHeight: maxSide)
        .aspectRatio(1, contentMode: .fit)
        .layoutPriority(-1)
    }

    /// The cover the mini player's grows into. Paused, it steps back a little.
    func flyingCover(side: CGFloat, readingOffset: CGSize? = nil) -> some View {
        let small = readingOffset != nil && readsAlong && side > 0 ? 44 / side : nil
        return CoverArtView(
            audiobook: audiobook, size: side,
            cornerRadius: small.map { 11 / $0 } ?? PlayerMorph.Side.player.coverCornerRadius
        )
        .id(audiobook.id)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { coverFrame = $0 }
        .nudges(scale: 0.955, trigger: showsReadAlongTip)
        .contentShape(Rectangle())
        .onTapGesture { if readingOffset != nil { withHapticFeedback { read(!readsAlong) } } }
        .accessibilityAddTraits(readingOffset == nil ? [] : .isButton)
        .accessibilityHint(readingOffset == nil ? "" : NSLocalizedString(
            readsAlong ? "Back to the Cover" : "Read Along", comment: "What a tap on the cover does"
        ))
        .accessibilityIdentifier(AccessibilityIdentifiers.Player.coverArt)
        .flies(.cover, on: .player, showing: audiobook, with: playerRouter?.morph)
        .scaleEffect(small ?? (audioManager.playbackState == .paused ? 0.93 : 1))
        .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.62), value: audioManager.playbackState == .paused)
        .offset(small == nil ? .zero : readingOffset ?? .zero)
    }

    // MARK: Reading along

    func read(_ reads: Bool) {
        showsReadAlongTip = false
        OneTimeTip.readAlong.markSeen()
        withAnimation(reduceMotion ? nil : .spring(response: reads ? 0.48 : 0.36, dampingFraction: reads ? 0.8 : 0.9)) {
            readsAlong = reads
        }
    }

    /// What is being said, where the cover and the chapter's name were.
    @ViewBuilder
    var readAlong: some View {
        if readsAlong {
            ReadAlongView(audiobook: audiobook).takesOwnTextSize().id(audiobook.id).transition(.opacity)
        }
    }

    /// Over the bottom of the cover, whose tap it is about.
    @ViewBuilder
    var readAlongTip: some View {
        ZStack {
            if showsReadAlongTip {
                TipBubble(
                    title: NSLocalizedString("Want to read along?", comment: "Tip title: the player's cover"),
                    message: NSLocalizedString("Tap the cover.", comment: "Tip message: the player's cover"),
                    arrowEdge: .top, arrowMiddle: 123
                ) { withAnimation { showsReadAlongTip = false } }
                    .padding(.leading, 38)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.86, anchor: .top).combined(with: .opacity))
            }
        }
        .task(id: audioManager.isReady) {
            // Only what is on this device can be read.
            guard OneTimeTip.readAlong.isDue, !SkipLengthTip.isDue, !readsAlong,
                  audioManager.player?.tracks.first?.url.isFileURL == true else { return }
            try? await Task.sleep(for: .milliseconds(1600))
            guard !Task.isCancelled, !readsAlong else { return }
            OneTimeTip.readAlong.markSeen()
            withAnimation(.spring(response: 0.36, dampingFraction: 0.72)) { showsReadAlongTip = true }
        }
    }

    // MARK: Chapter

    /// The chapter between the two arrows that change it. Its name opens the list, where the list is
    /// not already beside it.
    /// `inPopover`: beside the fold, it comes out of the name and leaves the cover in sight.
    func chapterRow(opensList: Bool, inPopover: Bool = false) -> some View {
        let chapters = chapters
        return HStack(spacing: 8) {
            if !chapters.isEmpty {
                ChapterArrow(isNext: false) { audioManager.skipToPreviousChapter() }
            }

            if opensList, !chapters.isEmpty {
                Button {
                    withHapticFeedback {
                        if inPopover { showingChapterPopover = true } else { showingChapterList = true }
                    }
                } label: {
                    chapterName(in: chapters, opensList: true)
                }
                .buttonStyle(.plain)
                .accessibilityHint(NSLocalizedString("Chapters", comment: "Chapter list sheet title"))
                .accessibilityIdentifier(AccessibilityIdentifiers.Player.chaptersButton)
                .popover(isPresented: $showingChapterPopover, arrowEdge: .top) {
                    BookContentsView(audiobook: audiobook, opensOn: .chapters).equatable()
                        .takesOwnTextSize()
                        .frame(idealWidth: 400, idealHeight: 520)
                }
            } else {
                chapterName(in: chapters, opensList: false).accessibilityElement(children: .combine)
            }

            if !chapters.isEmpty {
                ChapterArrow(isNext: true) { audioManager.skipToNextChapter() }
            }
        }
    }

    private func chapterName(in chapters: [ChapterModel], opensList: Bool) -> some View {
        AtPlayhead { time in
            let index = chapters.currentIndex(at: time)
            ChapterHeading(
                index: index, title: chapterTitle(in: chapters, at: time),
                line: index.map { Self.chapterPosition($0, of: chapters.count) } ?? credits,
                showsChevron: opensList
            )
        }
        .frame(maxWidth: .infinity, minHeight: 52)
        .contentShape(Rectangle())
    }

    /// "Chapter 14 of 42".
    private static func chapterPosition(_ index: Int, of count: Int) -> String {
        String(
            format: NSLocalizedString("Chapter %d of %d", comment: "Player: which chapter is playing, of how many"),
            index + 1, count
        )
    }

    // MARK: Transport

    func transport(playSize: CGFloat) -> some View {
        HStack {
            SkipButton(.backward, label: skipLabel).skipLengthTip()

            Spacer(minLength: 8)

            Button {
                withHapticFeedback(.medium) {
                    if audioManager.playbackState != .loading { audioManager.togglePlayback() }
                }
            } label: {
                PlayPauseIcon(tint: .onAccent)
                    .font(.system(size: playSize * 0.38, weight: .bold))
                    .foregroundStyle(Color.onAccent)
                    // A triangle looks off centre when it is centred.
                    .offset(x: audioManager.playbackState == .paused ? 3 : 0)
                    .frame(width: playSize, height: playSize)
                    .background(.tint, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(audioManager.playbackState == .loading)
            .accessibilityLabel(PlayPauseIcon.label(for: audioManager.playbackState))
            .accessibilityValue(audioManager.waitNotice)
            .accessibilityShowsLargeContentViewer { PlayPauseIcon.largeLabel(for: audioManager.playbackState) }
            .accessibilityIdentifier(AccessibilityIdentifiers.Player.playPauseButton)

            Spacer(minLength: 8)

            SkipButton(.forward, label: skipLabel)
        }
    }

    private func skipLabel(_ systemImage: String) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: 34, weight: .regular))
            .frame(width: 64, height: 64)
            .contentShape(Rectangle())
    }
}
