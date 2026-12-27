import AudiobookShelfClient
import SwiftUI

/// The conversation with the Librarian: how the listener feels, and one audiobook at a time. On a large
/// screen, and either side of iPhone Duo's fold, the audiobook sits beside the conversation.
struct LibrarianView: View {
    /// The older offer the listener tapped, on a large screen; nil shows the last one.
    @State private var pickedTurn: UUID?
    @State private var showsMemory = false
    @State private var showsHistory = false
    @State private var openedSeries: AudiobookShelfAPI.Series?
    /// What was there with the page does not come in by itself.
    @State private var isOpen = false
    @Environment(\.isFoldSplit) private var isFoldSplit
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    private let conversation = LibrarianConversation.shared

    /// The turn whose audiobook is beside the conversation.
    private var shown: (turn: UUID, offer: LibrarianConversation.Offer)? {
        let offers = conversation.offers
        return offers.last { $0.turn == pickedTurn } ?? offers.last
    }

    private var isPhone: Bool { horizontalSizeClass != .regular && !isFoldSplit }

    var body: some View {
        FoldSplit {
            talk(isBeside: true, margin: 20)
        } secondary: {
            side(coverSize: 204).padding(.horizontal, 16)
        } fallback: {
            GeometryReader { geometry in
                let width = geometry.size.width
                if horizontalSizeClass == .regular, width >= WideLayout.minimumWidth {
                    HStack(alignment: .top, spacing: width >= 900 ? 56 : 34) {
                        talk(isBeside: true, margin: WideLayout.bleed)
                            .frame(maxWidth: 620 + WideLayout.bleed * 2)
                            .padding(.horizontal, -WideLayout.bleed)
                            .frame(maxWidth: .infinity)
                        side(coverSize: 216).frame(width: width >= 900 ? 330 : 290)
                    }
                    .padding(.horizontal, WideLayout.margin)
                } else {
                    talk(isBeside: false, margin: 20)
                }
            }
        }
        .background(backdrop)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { LibrarianHeading() }
            if !conversation.turns.isEmpty || !LibrarianHistory.shared.conversations.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        withHapticFeedback { showsHistory = true }
                    } label: {
                        Image(systemName: "clock.arrow.circlepath")
                    }
                    .accessibilityLabel(LibrarianHistorySheet.title)
                    .accessibilityIdentifier(AccessibilityIdentifiers.Librarian.historyButton)
                }
            }
            // Beside the conversation otherwise.
            if isPhone {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        withHapticFeedback { showsMemory = true }
                    } label: {
                        Image(systemName: "bookmark")
                    }
                    .accessibilityLabel(LibrarianMemorySheet.title)
                    .accessibilityIdentifier(AccessibilityIdentifiers.Librarian.tastesButton)
                }
            }
        }
        // A conversation needs the height, and its field sits where the tabs would be.
        .toolbar(isPhone ? .hidden : .automatic, for: .tabBar)
        .sheet(isPresented: $showsMemory) { LibrarianMemorySheet() }
        .sheet(isPresented: $showsHistory) { LibrarianHistorySheet() }
        .onChange(of: conversation.turns.last?.id) { pickedTurn = nil }
        .onAppear { isOpen = true }
        .environment(\.openedServerSeries, $openedSeries)
        .navigationDestination(item: $openedSeries) { series in
            let library = AudiobookShelfService.shared.primary?.library ?? ""
            AudiobookShelfSeriesView(series: series, library: library).environment(\.audiobookShelfLibrary, library)
        }
    }

    /// `margin` is inside what scrolls, which cuts at its edges the light of the orb and the bar over it.
    private func talk(isBeside: Bool, margin: CGFloat) -> some View {
        VStack(spacing: 0) {
            LibrarianTranscript(isBeside: isBeside, margin: margin, shownTurn: shown?.turn) { pickedTurn = $0 }
            LibrarianComposer().padding(.horizontal, margin)
        }
    }

    private func side(coverSize: CGFloat) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let shown {
                    LibrarianOfferView(offer: shown.offer, layout: .beside(cover: coverSize)).arrives(1, when: isOpen).id(shown.turn)
                } else {
                    Text(NSLocalizedString(
                        "My advice will show here, with a way to listen to it at once.",
                        comment: "The Librarian, on a large screen: where the audiobook will be"
                    ))
                    .scaledFont(15.5)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 30)
                    .overlay {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .strokeBorder(.primary.opacity(0.28), style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))
                    }
                }
                LibrarianMemory(showsTitle: true).padding(.top, 26)
            }
            .padding(.vertical, 14)
        }
        .scrollIndicators(.hidden)
    }

    /// The offered audiobook's, as the player and the pages of books have it.
    @ViewBuilder
    private var backdrop: some View {
        if case .owned(let book)? = shown?.offer.book, let entry = LibraryEntry.entry(of: book)?.book {
            BookBackdrop(audiobook: entry)
        } else {
            PageBackground()
        }
    }
}

/// The Librarian as a tab of its own, in the sidebar of iPad and Mac.
struct LibrarianTabView: View {
    var body: some View {
        NavigationStack {
            LibrarianView().serverSeriesDestinations(library: AudiobookShelfService.shared.primary?.library ?? "")
        }
    }
}

/// Who speaks, and who answers for them.
private struct LibrarianHeading: View {
    var body: some View {
        HStack(spacing: 10) {
            LibrarianOrb(size: 24)
                .coverPlace(CoverSpot(spot: .headingOrb, cover: CoverSpot.orb), cornerRadius: 0) { AnyView(LibrarianOrb.flying($0)) }
            VStack(alignment: .leading, spacing: 0) {
                Text(NSLocalizedString("The Librarian", comment: "Who recommends books, in a conversation"))
                    .scaledFont(15, weight: .semibold)
                Text(LibrarianConversation.hasChatGPT
                    ? NSLocalizedString("with your ChatGPT", comment: "Under The Librarian: who writes the answers")
                    : NSLocalizedString("on this device", comment: "Under The Librarian: who writes the answers"))
                    .scaledFont(12.5)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
        }
        .rises(by: 0, after: 0.2, when: PageFlights.shared.isArriving)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

extension LibraryEntry {
    /// The audiobook the Librarian spoke of, as it is now.
    @MainActor
    static func entry(of book: ShelfBook) -> LibraryEntry? {
        if let id = UUID(uuidString: book.id), let entry = inLibrary(id) { entry } else { onServer(book.id) }
    }
}
