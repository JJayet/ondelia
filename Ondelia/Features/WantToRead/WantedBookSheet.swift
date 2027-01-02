import SwiftUI

extension View {
    /// What can be done with a book of Want to Read.
    func wantedBookSheet(_ book: Binding<WantedBook?>) -> some View {
        modifier(WantedBookOpening(book: book))
    }
}

/// The book's sheet, then its files: the sheet closes before they are asked for, so that none is over another.
private struct WantedBookOpening: ViewModifier {
    @Binding var book: WantedBook?
    @State private var toImport: WantedBook?
    @State private var importing: WantedBook?

    func body(content: Content) -> some View {
        content
            .sheet(item: $book, onDismiss: askForFiles) { book in
                WantedBookSheet(book: book) { toImport = book }
            }
            .sheet(item: $importing) { book in
                DocumentPickerView { urls in
                    importing = nil
                    let id = book.id
                    // Labelled: a trailing closure would be the one told what failed.
                    AudiobookManager.shared.handleImportRequest(
                        urls: urls, onImported: { WantedBooks.shared.arrived(id, among: $0) }
                    )
                }
                .ignoresSafeArea()
            }
    }

    private func askForFiles() {
        importing = toImport
        toImport = nil
    }
}

private struct WantedBookSheet: View {
    let book: WantedBook
    let onImport: () -> Void
    @State private var isOpeningHardcover = false
    @State private var hasHardcoverFailed = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                RowOrColumn(spacing: 16, columnSpacing: 12) {
                    WantedCoverView(book: book, size: 92, cornerRadius: 13).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(book.title).scaledFont(20, weight: .bold).accessibilityAddTraits(.isHeader)
                        if let meta = book.meta { Text(meta).scaledFont(14).foregroundStyle(Color.quietText) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if let reason = book.reason {
                    Text(reason).scaledFont(16, weight: .medium).padding(.top, 16)
                }
                Text(book.origin).scaledFont(13.5).foregroundStyle(Color.quietText).padding(.top, book.reason == nil ? 16 : 5)

                Button(NSLocalizedString("I Have This Book, Import It", comment: "Want to Read: pick the files of this very book")) {
                    withHapticFeedback {
                        onImport()
                        dismiss()
                    }
                }
                .buttonStyle(.capsule())
                .padding(.top, 18)
                .accessibilityIdentifier(AccessibilityIdentifiers.WantToRead.importButton)

                if let id = book.hardcoverID, HardcoverService.shared.isLinked { hardcoverButton(id) }

                Button(
                    NSLocalizedString("Remove from Want to Read", comment: "Want to Read: the listener no longer wants this book"),
                    role: .destructive
                ) {
                    withHapticFeedback {
                        WantedBooks.shared.remove(book.id)
                        dismiss()
                    }
                }
                .buttonStyle(.text)
                .scaledFont(15.5, weight: .semibold)
                .foregroundStyle(Color.deleteRed)
                .padding(.vertical, 2)
                .accessibilityIdentifier(AccessibilityIdentifiers.WantToRead.removeButton)
            }
            .padding([.horizontal, .bottom], 24)
            // Under the close button.
            .padding(.top, 72)
        }
        .overlay(alignment: .topLeading) { SheetCloseButton().padding(16) }
        .tintedSheet()
        .presentationDetents([.medium, .large])
    }

    private static let hardcoverFailure = NSLocalizedString(
        "Hardcover did not answer. Try again in a moment.", comment: "Collection page: the series could not be changed"
    )

    @ViewBuilder
    private func hardcoverButton(_ id: Int) -> some View {
        Button {
            withHapticFeedback {}
            Task {
                (isOpeningHardcover, hasHardcoverFailed) = (true, false)
                defer { isOpeningHardcover = false }
                if let url = await HardcoverService.shared.page(ofBook: id) {
                    openURL(url)
                } else {
                    hasHardcoverFailed = true
                    AccessibilityNotification.Announcement(Self.hardcoverFailure).post()
                }
            }
        } label: {
            HStack {
                Text(NSLocalizedString("See on Hardcover", comment: "Want to Read: open the book's page on the web"))
                    .scaledFont(15.5, weight: .semibold)
                Spacer()
                if isOpeningHardcover { ProgressView() }
            }
            .frame(minHeight: 52)
            .overlay(alignment: .bottom) { Rectangle().fill(.primary.opacity(0.1)).frame(height: 0.5) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isOpeningHardcover)
        .padding(.top, 6)
        if hasHardcoverFailed {
            Text(Self.hardcoverFailure).scaledFont(13.5).foregroundStyle(Color.hardcoverAmber).padding(.top, 8)
        }
    }
}
