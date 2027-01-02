import LibraryModels
import SwiftUI

extension LibraryView {
    static let gridDensityChoices = [2, 3, 4]

    /// "Spacious", "Medium", "Compact" for the stored 2, 3, 4.
    static func gridDensityName(_ columns: Int) -> String {
        switch columns {
        case ...2: return NSLocalizedString("Spacious", comment: "Grid density: largest covers")
        case 3: return NSLocalizedString("Medium", comment: "Grid density: medium covers")
        default: return NSLocalizedString("Compact", comment: "Grid density: smallest covers")
        }
    }

    /// The density kept to, as large text allows: under a cover as narrow as the listener chose, a title would be
    /// a word or two. Two covers on a phone, then one.
    static func gridColumns(for density: Int, at size: DynamicTypeSize) -> Int {
        guard size.isAccessibilitySize else { return density }
        return size >= .accessibility3 ? 1 : min(density, 2)
    }

    enum ViewMode: String, CaseIterable {
        case grid = "grid"
        case list = "list"
        /// iPad and Mac only: sortable columns, collections folded (design 7b).
        case table = "table"

        var displayName: String {
            switch self {
            case .list: return NSLocalizedString("List", comment: "List view mode")
            case .grid: return NSLocalizedString("Grid", comment: "Grid view mode")
            case .table: return NSLocalizedString("Table", comment: "Table view mode")
            }
        }

        var icon: String {
            switch self {
            case .list: return "list.bullet"
            case .grid: return "square.grid.2x2"
            case .table: return "tablecells"
            }
        }
    }

    enum SortOption: String, CaseIterable {
        case title = "title"
        case author = "author"
        case lastPlayed = "lastPlayed"
        case dateAdded = "dateAdded"
        case progress = "progress"

        var displayName: String {
            switch self {
            case .title: return NSLocalizedString("Title", comment: "Sort by title")
            case .author: return NSLocalizedString("Author", comment: "Sort by author")
            case .lastPlayed: return NSLocalizedString("Recently Played", comment: "Sort by recently played")
            case .dateAdded: return NSLocalizedString("Date Added", comment: "Sort by date added")
            case .progress: return NSLocalizedString("Progress", comment: "Sort by progress")
            }
        }

        /// Titles and authors compare the way Finder and the Files app compare them, so
        /// "Chapter 10" lands after "Chapter 2" instead of before it.
        func isOrderedBefore(_ lhs: AudiobookModel, _ rhs: AudiobookModel) -> Bool {
            switch self {
            case .title:
                return Self.byTitle(lhs, rhs)
            case .author:
                let names = (lhs.author ?? "").localizedStandardCompare(rhs.author ?? "")
                return names == .orderedSame ? Self.byTitle(lhs, rhs) : names == .orderedAscending
            case .lastPlayed:
                guard lhs.lastPlayed == rhs.lastPlayed else { return lhs.lastPlayed > rhs.lastPlayed }
                return Self.byImportOrder(lhs, rhs)
            case .dateAdded:
                guard lhs.dateAdded != rhs.dateAdded else { return Self.byTitle(lhs, rhs) }
                return lhs.dateAdded > rhs.dateAdded
            case .progress:
                // How far through, not how many seconds in.
                guard lhs.progressFraction == rhs.progressFraction else {
                    return lhs.progressFraction > rhs.progressFraction
                }
                return Self.byImportOrder(lhs, rhs)
            }
        }

        /// Ties are broken by import order, not left to `sorted`, which is not stable. A library of
        /// books that were never played has every `lastPlayed` equal, and without this the file
        /// order the import took such care to preserve comes out shuffled.
        private static func byImportOrder(_ lhs: AudiobookModel, _ rhs: AudiobookModel) -> Bool {
            guard lhs.dateAdded == rhs.dateAdded else { return lhs.dateAdded < rhs.dateAdded }
            return byTitle(lhs, rhs)
        }

        private static func byTitle(_ lhs: AudiobookModel, _ rhs: AudiobookModel) -> Bool {
            let titles = (lhs.title ?? "").localizedStandardCompare(rhs.title ?? "")
            return titles == .orderedSame
                ? lhs.id.uuidString < rhs.id.uuidString
                : titles == .orderedAscending
        }
    }

    enum FilterOption: String, CaseIterable {
        case all = "all"
        case inProgress = "inProgress"
        case completed = "completed"
        case notStarted = "notStarted"
        /// Audio on this device: plays offline.
        case downloaded = "downloaded"

        var displayName: String {
            switch self {
            case .all: return NSLocalizedString("All", comment: "Filter: all audiobooks")
            case .inProgress: return NSLocalizedString("In Progress", comment: "Filter: books in progress")
            case .completed: return NSLocalizedString("Completed", comment: "Filter: completed books")
            case .notStarted: return NSLocalizedString("Not Started", comment: "Filter: books not started")
            // Its own key: "Downloaded" is already the singular status ("Téléchargé").
            case .downloaded: return String(localized: "filter.downloaded", defaultValue: "Downloaded", comment: "Filter: books with audio on this device")
            }
        }
    }
}
