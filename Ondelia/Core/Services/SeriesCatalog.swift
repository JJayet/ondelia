import Foundation
import LibraryModels

/// One volume of a series as Hardcover lists it — owned or not.
struct SeriesVolume: Codable, Hashable, Identifiable, Sendable {
    let bookID: Int
    let title: String
    let position: Double?
    var artworkURL: URL? = nil

    var id: Int { bookID }

    /// "#2", or nil for a volume whose place Hardcover does not record.
    var badge: String? {
        HardcoverLink(id: bookID, title: title, author: "", seriesPosition: position).volumeBadge
    }

    /// Hardcover counts a series' main books but does not mark them. They are the ones with a whole number:
    /// a prequel is 0 or 0.5, a novella 3.5, a guide has none.
    static func isMain(_ position: Double?) -> Bool {
        guard let position else { return false }
        return position >= 1 && position.rounded() == position
    }
}

/// What Hardcover says a series contains, kept between launches.
///
/// In `UserDefaults` rather than SwiftData: it is a cache of someone else's catalogue, a few
/// dozen short rows per series, and losing it costs one request.
@MainActor
enum SeriesCatalog {
    private static let prefix = "hardcover.series.v4."
    /// Without the books that have no number. Read until the series is asked for again.
    private static let oldPrefix = "hardcover.series.v3."
    private static let optionsPrefix = "hardcover.seriesOptions."
    private static let chosenKey = "hardcover.chosenSeries"

    /// Those read already: a collection's page asks a dozen times as it is drawn.
    private static var known: [Int: [SeriesVolume]] = [:]

    static func volumes(for seriesID: Int) -> [SeriesVolume] {
        if let volumes = known[seriesID] { return volumes }
        let volumes: [SeriesVolume] = read(prefix + String(seriesID)) ?? read(oldPrefix + String(seriesID)) ?? []
        known[seriesID] = volumes
        return volumes
    }

    /// Whether it was read in full.
    static func isCurrent(_ seriesID: Int) -> Bool {
        let volumes: [SeriesVolume]? = read(prefix + String(seriesID))
        return volumes?.isEmpty == false
    }

    static func store(_ volumes: [SeriesVolume], for seriesID: Int) {
        known[seriesID] = volumes
        write(volumes, prefix + String(seriesID))
        UserDefaults.standard.removeObject(forKey: oldPrefix + String(seriesID))
    }

    // MARK: - A book's series

    /// The series Hardcover lists a book in, once it was asked.
    static func options(forBook bookID: Int) -> [HardcoverAPI.SeriesRef]? { read(optionsPrefix + String(bookID)) }

    static func store(_ options: [HardcoverAPI.SeriesRef], forBook bookID: Int) {
        write(options, optionsPrefix + String(bookID))
    }

    /// The book left the Library.
    static func forget(book bookID: Int) { UserDefaults.standard.removeObject(forKey: optionsPrefix + String(bookID)) }

    /// Whether the listener said this is the one they follow.
    static func isChosen(_ seriesID: Int) -> Bool {
        (UserDefaults.standard.array(forKey: chosenKey) as? [Int] ?? []).contains(seriesID)
    }

    static func markChosen(_ seriesID: Int) {
        guard !isChosen(seriesID) else { return }
        let chosen = UserDefaults.standard.array(forKey: chosenKey) as? [Int] ?? []
        UserDefaults.standard.set(chosen + [seriesID], forKey: chosenKey)
    }

    private static func read<Value: Decodable>(_ key: String) -> Value? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    private static func write(_ value: some Encodable, _ key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}
