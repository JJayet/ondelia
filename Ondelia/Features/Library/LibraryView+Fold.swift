import SwiftUI

// MARK: - Either side of the fold
//
// iPhone Duo: what to pick up on the left and the shelf on the right, each half a screen of its own.
extension LibraryView {
    func foldPicks(_ shelf: LibraryShelf.Content) -> some View {
        VStack(spacing: 0) {
            wideHeader(shelf.books)
            if AudiobookShelfService.shared.isSignedIn, !blendsServer { sourcePicker }
            ScrollView {
                shelfTop(shelf)
                    .padding(.horizontal, shelfMargin)
                    .padding(.vertical, 12)
            }
        }
    }

    /// The table needs the whole width for its columns; half a screen reads it as the list.
    @ViewBuilder
    func foldShelf(_ shelf: LibraryShelf.Content) -> some View {
        if showsServer {
            AudiobookShelfShelfView()
        } else {
            Group {
                switch viewMode {
                case .grid: gridModeContent(shelf, shelfOnly: true)
                case .list, .table: listModeContent(shelf, shelfOnly: true)
                }
            }
            .serverSeriesDestinations(library: AudiobookShelfService.shared.primary?.library ?? "")
        }
    }
}
