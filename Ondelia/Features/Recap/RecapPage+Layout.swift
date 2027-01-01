import LibraryModels
import SwiftUI

// MARK: - Layout
extension RecapPage {
    @ToolbarContentBuilder
    var buttons: some ToolbarContent {
        if place != .page {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    withHapticFeedback { if isCover { player.end() } else { close() } }
                } label: {
                    Label(NSLocalizedString("Close", comment: "Close button"), systemImage: "xmark")
                }
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier(AccessibilityIdentifiers.Recap.closeButton)
            }
        }
        if isReady {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    withHapticFeedback {
                        player.pause()
                        showsSettings = true
                    }
                } label: {
                    Label(
                        NSLocalizedString("Summary Settings", comment: "The story so far: opens its settings"), systemImage: "gearshape"
                    )
                }
                .accessibilityIdentifier(AccessibilityIdentifiers.Recap.settingsButton)
            }
        }
    }

    var narrow: some View {
        VStack(spacing: 0) {
            heading
            content(margin: 24)
            if isReady, !isTyping { controls.padding(.horizontal, 16).padding(.bottom, 8).rises(4, by: 120, after: 0.1, when: arrives) }
        }
        // iPhone Duo has its bars beside the page, and nothing over it.
        .onGeometryChange(for: Bool.self) {
            abs($0.safeAreaInsets.trailing - $0.safeAreaInsets.leading) < 20
        } action: { isUnderBar = $0 }
        // Over the keyboard, they would leave no room for the name.
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            if tab == .people, !showsQuestion { isTyping = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            isTyping = false
        }
    }

    private var arrives: Bool { PageFlights.shared.isArriving }

    /// On the line of the bar, between its buttons: the cover flies to it, which the bar's own title has no room for.
    /// Larger text has a line of its own under them.
    private var heading: some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let isBeside = isUnderBar && !isLarge
        return HStack(spacing: 13) {
            CoverArtView(audiobook: audiobook, size: 54, cornerRadius: 13)
                .coverPlace(.recap, of: .book(audiobook), cornerRadius: 13)
            VStack(alignment: .leading, spacing: 1) {
                Text(RecapSettingsView.title)
                    .scaledFont(21, weight: .bold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Text(audiobook.title ?? AudiobookModel.unknownTitle)
                    .scaledFont(13.5)
                    .foregroundStyle(Color.quietText)
                    .lineLimit(isLarge ? 2 : 1)
                    .minimumScaleFactor(0.85)
            }
            .rises(0, by: 26, after: 0.05, when: arrives)
            Spacer(minLength: 0)
        }
        .padding(.leading, isBeside ? 68 : 24)
        .padding(.trailing, isBeside ? 66 : 24)
        .padding(.top, isBeside ? -49 : 14)
        .padding(.bottom, 12)
    }

    func sleeve(coverSize: CGFloat) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            CoverArtView(audiobook: audiobook, size: coverSize, cornerRadius: 20)
                .coverPlace(.recap, of: .book(audiobook), cornerRadius: 20)
            Text(audiobook.title ?? AudiobookModel.unknownTitle)
                .scaledFont(22, weight: .bold)
                .multilineTextAlignment(.center)
                .padding(.top, 22)
            if let author = audiobook.author {
                Text(author).scaledFont(15).foregroundStyle(Color.quietText).padding(.top, 5)
            }
            if isReady { controls.padding(.top, 28) }
            Spacer(minLength: 0)
        }
        .scrollsWhenLarge()
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    func content(margin: CGFloat) -> some View {
        if isReady {
            VStack(alignment: .leading, spacing: 0) {
                if !isPhone {
                    Text(RecapSettingsView.title)
                        .scaledFont(26, weight: .bold)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.horizontal, margin)
                        .padding(.bottom, 10)
                }
                if hasNotes { tabs.padding(.horizontal, max(margin - 10, 0)).rises(1, by: 40, after: 0.05, when: arrives) }
                page(margin: margin)
                    .mask(fade)
                    .slidesIn(from: side)
                    .id(tab)
                    .rises(2, by: 40, after: 0.05, when: arrives)
            }
            .frame(maxWidth: 680, maxHeight: .infinity, alignment: .top)
            .frame(maxWidth: .infinity)
        } else {
            RecapPreparation(audiobook: audiobook)
                .padding(.horizontal, margin)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .rises(1, by: 40, after: 0.05, when: arrives)
        }
    }

    private var fade: some View {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0), .init(color: .black, location: 0.025),
                .init(color: .black, location: 0.94), .init(color: .clear, location: 1)
            ],
            startPoint: .top, endPoint: .bottom
        )
    }

    private var tabs: some View {
        typealias IDs = AccessibilityIdentifiers.Recap
        return GlidingTabs(
            items: [
                .init(id: Tab.story, name: NSLocalizedString("The Story", comment: "The story so far: tab"), identifier: IDs.storyTab),
                .init(id: .plot, name: NSLocalizedString("Plotlines", comment: "The story so far: tab"), identifier: IDs.plotTab),
                .init(id: .people, name: NSLocalizedString("Characters", comment: "The story so far: tab"), identifier: IDs.peopleTab),
                .init(id: .chapters, name: ChapterNotes.unit(of: audiobook).all, identifier: IDs.chaptersTab)
            ],
            shown: tab, pillFill: .primary.opacity(0.13), gap: 10
        ) { show($0) }
    }

    @ViewBuilder
    private func page(margin: CGFloat) -> some View {
        switch tab {
        case .story:
            RecapStory(
                audiobook: audiobook, length: length, margin: margin, failure: failure, onLength: change, onQuestion: { ask() },
                onPlotline: { show(.plot, at: $0) }
            )
        case .plot:
            RecapPlot(audiobook: audiobook, margin: margin, target: plotline, onAsk: { ask($0) }, onChapter: { show(.chapters, at: $0) })
        case .people:
            RecapPeople(audiobook: audiobook, margin: margin, onQuestion: { ask() }, onListen: listen)
        case .chapters:
            RecapChapters(audiobook: audiobook, margin: margin, target: chapter, onListen: listen)
        }
    }

    private var controls: some View {
        VStack(spacing: 10) {
            RecapDock(audiobook: audiobook, length: length, isCover: isCover) { show(.chapters, at: $0) }
            Button {
                withHapticFeedback(.medium) { resume() }
            } label: {
                Text(resumeTitle)
            }
            .buttonStyle(.capsule())
            .accessibilityIdentifier(AccessibilityIdentifiers.Recap.skipButton)
        }
        .frame(maxWidth: 460)
        // They stay on the screen: past this size, there would be no room for the story.
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }

    private var resumeTitle: String {
        guard !audiobook.isFinished, ChapterNotes.unit(of: audiobook) == .chapter,
              let index = audiobook.sortedChapters.currentIndex(at: audiobook.latestPosition) else {
            return NSLocalizedString("Resume", comment: "Wide shelf: eyebrow over the book to pick up")
        }
        return String(format: NSLocalizedString("Resume at Chapter %d", comment: "The story so far: go on with the audiobook"), index + 1)
    }
}
