import SwiftUI

/// The cover of a book the Library does not hold: Hardcover's, or the title on the usual gradient.
struct WantedCoverView: View {
    let book: WantedBook
    let size: CGFloat
    var cornerRadius: CGFloat = 12

    var body: some View {
        AsyncImage(url: book.coverURL) { phase in
            if let image = phase.image {
                image.resizable().aspectRatio(contentMode: .fill)
            } else if book.coverURL != nil, phase.error == nil {
                Rectangle().fill(.quaternary)
            } else {
                CoverPlaceholder(title: book.title, author: book.author, tint: .fallback, side: size)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .background {
            CoverShadow(side: size, cornerRadius: cornerRadius, radius: size * 0.1, y: size * 0.05, opacity: 0.35)
        }
        .accessibilityHidden(true)
    }
}
