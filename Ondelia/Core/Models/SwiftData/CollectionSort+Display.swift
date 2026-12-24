import Foundation
import LibraryModels

extension CollectionSort {
    var displayName: String {
        switch self {
        case .manual: return NSLocalizedString("Manual", comment: "Collection order: as arranged by hand")
        case .seriesPosition: return NSLocalizedString("Series order", comment: "Collection order: Hardcover volume position")
        case .title: return NSLocalizedString("Title", comment: "Sort by title")
        case .author: return NSLocalizedString("Author", comment: "Sort by author")
        case .dateAdded: return NSLocalizedString("Date Added", comment: "Sort by date added")
        case .releaseDate: return NSLocalizedString("Publication date", comment: "Collection order: Hardcover release date")
        }
    }
}
