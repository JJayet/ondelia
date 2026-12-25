import SwiftUI

/// The cover of an audiobook, in the Library or still on the server.
struct EntryCoverView: View {
    let entry: LibraryEntry
    let size: CGFloat
    var cornerRadius: CGFloat = 12

    var body: some View {
        switch entry {
        case .book(let book): CoverArtView(audiobook: book, size: size, cornerRadius: cornerRadius, shadowOpacity: 0.3)
        case .server(let item): AudiobookShelfCover(item: item.id, title: item.title, size: size, cornerRadius: cornerRadius)
        }
    }
}
