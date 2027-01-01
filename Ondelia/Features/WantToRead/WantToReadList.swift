import SwiftUI

/// One book of Want to Read: a tap opens what can be done with it.
struct WantedBookRow: View {
    let book: WantedBook
    /// A card, on iPad and Mac, that also says where the idea came from.
    var isCard = false
    let onOpen: () -> Void

    var body: some View {
        Button {
            withHapticFeedback { onOpen() }
        } label: {
            RowOrColumn(alignment: .top, spacing: 15, columnSpacing: 10) {
                WantedCoverView(book: book, size: isCard ? 92 : 68)
                    .accessibilityHidden(true)
                    .coverPlace(CoverSpot(spot: .wanted, cover: book.id.uuidString), cornerRadius: 12) { _ in
                        // None lands here.
                        AnyView(EmptyView())
                    }
                VStack(alignment: .leading, spacing: 0) {
                    Text(book.title)
                        .scaledFont(16, weight: .semibold)
                        .wrapsWhenLarge(2)
                    if let meta = book.meta {
                        Text(meta).scaledFont(13).foregroundStyle(Color.quietText).wrapsWhenLarge().padding(.top, 3)
                    }
                    if let reason = book.reason {
                        Text(reason).scaledFont(14).wrapsWhenLarge(4).padding(.top, 6)
                    }
                    if isCard {
                        Text(book.origin).scaledFont(12.5).foregroundStyle(Color.quietText).padding(.top, 5)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(isCard ? 14 : 0)
            .padding(.vertical, isCard ? 0 : 14)
            .frame(maxHeight: isCard ? .infinity : nil, alignment: .top)
            .background(isCard ? Color.calmFill : .clear, in: .rect(cornerRadius: 22, style: .continuous))
            .overlay(alignment: .bottom) {
                if !isCard { Rectangle().fill(.primary.opacity(0.1)).frame(height: 0.5) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityIdentifiers.WantToRead.row)
    }
}

extension WantedBook {
    /// "Martha Wells · 3h 15m", of what is known.
    var meta: String? {
        let parts = [author, length].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// Under the list: where it is kept, and the way to share it with Hardcover. Above, what to expect of it
/// while it is empty.
struct WantToReadFooter: View {
    @AppStorage(LibrarianConversation.isOnKey) private var isLibrarianOn = true
    private let wanted = WantedBooks.shared
    private let hardcover = HardcoverService.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if wanted.books.isEmpty {
                Text(isLibrarianOn
                    ? NSLocalizedString(
                        "Nothing to read for now. Ask the Librarian for an idea: what you like ends up here.",
                        comment: "Want to Read: the list is empty"
                    )
                    : NSLocalizedString("Nothing to read for now.", comment: "Want to Read: the list is empty, and the Librarian switched off"))
                .scaledFont(15.5)
                .padding(.vertical, 14)
            }
            RowOrColumn(spacing: 14, columnSpacing: 0) {
                Text(status).scaledFont(14).foregroundStyle(Color.quietText)
                if !hardcover.isLinked {
                    HardcoverSignInButton(
                        title: NSLocalizedString("Connect Hardcover", comment: "Want to Read: share the list with Hardcover"),
                        fillsWidth: false
                    ) {
                        Task { await wanted.syncHardcover(force: true) }
                    }
                    .labelStyle(.titleOnly)
                    .buttonStyle(.text)
                    .scaledFont(14, weight: .semibold)
                    .accentText()
                }
            }
            .frame(minHeight: 56)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: hardcover.isLinked) { await wanted.syncHardcover() }
    }

    private var status: String {
        if hardcover.isLinked {
            return wanted.lastSync == nil
                ? NSLocalizedString("Waiting for Hardcover.", comment: "Want to Read: the shelf has not been read yet")
                : NSLocalizedString("Up to date with your Hardcover list.", comment: "Want to Read: in step with the shelf")
        }
        return SwiftDataController.isICloudSyncEnabled
            ? NSLocalizedString("Kept on your devices.", comment: "Want to Read: synced through iCloud, and nowhere else")
            : NSLocalizedString("Kept on this device.", comment: "Want to Read: not shared with anything")
    }
}

/// Want to Read as a tab of its own, in the sidebar of iPad and Mac.
struct WantToReadTabView: View {
    @State private var opened: WantedBook?
    private let wanted = WantedBooks.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    WantedArrivalView(insets: EdgeInsets(top: 0, leading: 0, bottom: 18, trailing: 0))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 330), spacing: 14, alignment: .top)], spacing: 14) {
                        ForEach(wanted.books) { book in
                            WantedBookRow(book: book, isCard: true) { opened = book }
                        }
                    }
                    WantToReadFooter()
                }
                .padding(.horizontal, WideLayout.margin)
                .padding(.vertical, 12)
            }
            .refreshable { await wanted.syncHardcover(force: true) }
            .background(PageBackground())
            .navigationTitle(NSLocalizedString("Want to Read", comment: "The books the listener wants and does not have yet"))
            .navigationBarTitleDisplayMode(.large)
        }
        .wantedBookSheet($opened)
    }
}
