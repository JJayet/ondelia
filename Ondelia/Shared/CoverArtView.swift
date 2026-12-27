import LibraryModels
import SwiftUI

/// Square cover art, used at every size from the mini player to the full player.
///
/// A book with no artwork gets the design's typographic placeholder — a gradient taken from the
/// same tint the screen is painted with, the title at the top, the author along the bottom.
struct CoverArtView: View {
    let audiobook: AudiobookModel?
    /// Fixed side, or `nil` to fill the available width as a square (library grid).
    var size: CGFloat?
    var cornerRadius: CGFloat = 16
    /// Darker where covers are fanned over one another. Never a `.shadow` on top: see `CoverShadow`.
    var shadowOpacity = 0.5

    var body: some View {
        if let size {
            art(side: size).frame(width: size, height: size)
        } else {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { GeometryReader { geometry in art(side: geometry.size.width) } }
        }
    }

    private func art(side: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        return Group {
            if let audiobook {
                CoverThumbnail(audiobook: audiobook, side: side) { placeholder(side: side) }
            } else {
                placeholder(side: side)
            }
        }
        .frame(width: side, height: side)
        .clipShape(shape)
        .overlay {
            // The lit top-left edge every card in the design carries.
            shape
                .fill(
                    LinearGradient(
                        colors: [.white.opacity(0.18), .clear],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .allowsHitTesting(false)
        }
        .background {
            CoverShadow(
                side: side, cornerRadius: cornerRadius, radius: side * 0.12, y: side * 0.06, opacity: shadowOpacity
            )
        }
        .accessibilityLabel(
            String(
                format: NSLocalizedString("Cover of %@", comment: "Audiobook cover accessibility label"),
                audiobook?.title ?? AudiobookModel.unknownTitle
            )
        )
    }

    private func placeholder(side: CGFloat) -> some View {
        CoverPlaceholder(
            title: audiobook?.title ?? AudiobookModel.unknownTitle,
            author: audiobook?.author ?? AudiobookModel.unknownAuthor,
            tint: CoverTintCache.tint(for: audiobook),
            side: side
        )
    }
}

/// The typographic cover of a book that has none. The text is dropped below 44pt: at that size it is
/// unreadable and reads as noise.
struct CoverPlaceholder: View {
    let title: String
    let author: String?
    let tint: CoverTint
    let side: CGFloat

    var body: some View {
        LinearGradient(colors: [tint.primary, tint.secondary], startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay(alignment: .topLeading) {
                if side >= 44 {
                    VStack(alignment: .leading) {
                        Text(title)
                            .font(.system(size: side * 0.115, weight: .bold))
                            .lineLimit(3)
                        Spacer(minLength: 0)
                        if let author {
                            Text(author.uppercased())
                                .font(.system(size: side * 0.055, weight: .semibold))
                                .tracking(side * 0.007)
                                .lineLimit(1)
                                .opacity(0.75)
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(side * 0.075)
                }
            }
    }
}

/// The cover at the size it is drawn. The nearest one in memory while it is being decoded, or a plain square, and `placeholder`
/// for an audiobook that has none.
private struct CoverThumbnail<Placeholder: View>: View {
    let audiobook: AudiobookModel
    let side: CGFloat
    /// Built only when it is drawn: its colours are read from the cover, which decodes it here and now.
    @ViewBuilder let placeholder: () -> Placeholder
    @Environment(\.displayScale) private var displayScale
    /// Held here as well as in the cache, which may drop it while it is on screen.
    @State private var loaded: (request: Request, image: UIImage)?
    /// Data that is no image: the placeholder is drawn, not a wait that never ends.
    @State private var unreadable: Request?

    private struct Request: Equatable {
        let bookID: UUID
        let tier: Int
        let revision: Int
    }

    private var request: Request {
        Request(
            bookID: audiobook.id,
            tier: CoverImageCache.tier(for: side * displayScale),
            revision: CoverRevision.shared.value
        )
    }

    private func image(for request: Request) -> UIImage? {
        if let loaded, loaded.request == request { return loaded.image }
        return CoverImageCache.cached(request.bookID, tier: request.tier)
    }

    var body: some View {
        let request = request
        let image = image(for: request)
        // Read only when there is nothing to draw: it brings the whole file in from the store.
        let isWaiting = image == nil && unreadable != request && audiobook.coverImageData != nil
        Group {
            if let image = image ?? (isWaiting ? CoverImageCache.nearest(request.bookID, tier: request.tier) : nil) {
                Image(uiImage: image).resizable().aspectRatio(contentMode: .fill)
            } else if isWaiting {
                Rectangle().fill(.quaternary)
            } else {
                placeholder()
            }
        }
        .task(id: isWaiting ? request : nil) {
            guard isWaiting else { return }
            let image = await CoverImageCache.load(for: audiobook, tier: request.tier)
            // Scrolled away or replaced meanwhile: that says nothing about the image.
            guard !Task.isCancelled, request == self.request else { return }
            if let image { loaded = (request, image) } else { unreadable = request }
        }
    }
}
