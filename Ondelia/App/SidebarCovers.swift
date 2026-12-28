import LibraryModels
import SwiftUI
import UIKit

/// The covers beside the sidebar's collections: the audiobook to hear next in each, already at the
/// size of an icon, which is the only size a tab draws one at.
@MainActor
@Observable
final class SidebarCovers {
    private static let side: CGFloat = 22
    private var images: [UUID: UIImage] = [:]

    /// None until it is drawn, and for a collection with no cover of its own.
    subscript(collection: CollectionModel) -> UIImage? { images[collection.id] }

    func draw(_ collections: [CollectionModel]) async {
        for collection in collections {
            let group = CollectionGroup(
                collection: collection, books: AudiobookManager.shared.orderedBooks(in: collection)
            )
            let cover: UIImage? = if let book = group.currentBook ?? group.books.first {
                await CoverImageCache.load(for: book, tier: CoverImageCache.tiers[0])
            } else {
                nil
            }
            // A cover also comes back empty when its drawing was replaced: the newer one decides.
            guard !Task.isCancelled else { return }
            images[collection.id] = cover.map { Self.icon($0) }
        }
    }

    private static func icon(_ cover: UIImage) -> UIImage {
        let frame = CGRect(x: 0, y: 0, width: side, height: side)
        // Filled, as covers are everywhere: one that is not square loses its edges, not its shape.
        let scale = max(side / max(cover.size.width, 1), side / max(cover.size.height, 1))
        let size = CGSize(width: cover.size.width * scale, height: cover.size.height * scale)
        return UIGraphicsImageRenderer(size: frame.size).image { _ in
            UIBezierPath(roundedRect: frame, cornerRadius: 5).addClip()
            cover.draw(in: CGRect(
                x: (side - size.width) / 2, y: (side - size.height) / 2, width: size.width, height: size.height
            ))
        }
        .withRenderingMode(.alwaysOriginal)
    }
}
