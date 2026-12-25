import CryptoKit
import Foundation
import LibraryModels
import Observation

/// What there is to tell around the listener's audiobooks. Off until they switch it on, since it asks
/// Wikipedia; what comes back is kept on this device, so an audiobook is looked up once.
@MainActor
@Observable
final class BookTidbits {
    static let shared = BookTidbits()
    static let key = "tidbits.isOn"

    /// Nil until the listener was asked.
    private(set) var isOn: Bool?
    /// By audiobook, as named when it was looked up: under another title or author it is another one.
    private var found: [String: Tidbits] = [:]
    @ObservationIgnored private var looking: Set<String> = []
    @ObservationIgnored private var last: Task<Void, Never>?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let mind: @MainActor () -> TidbitMind?

    /// Caches: Wikipedia has it all, so the system may purge it.
    init(
        defaults: UserDefaults = .standard, folder: URL = .cachesDirectory.appending(path: "Tidbits"),
        mind: @escaping @MainActor () -> TidbitMind? = { TidbitMind.current }
    ) {
        self.defaults = defaults
        self.folder = folder
        self.mind = mind
        isOn = defaults.object(forKey: Self.key) as? Bool
    }

    func setOn(_ isOn: Bool) {
        self.isOn = isOn
        defaults.set(isOn, forKey: Self.key)
        guard !isOn else { return }
        last?.cancel()
        found = [:]
        try? FileManager.default.removeItem(at: folder)
    }

    /// Nil while it is being looked for, and while this is off.
    func tidbits(around audiobook: AudiobookModel) -> Tidbits? {
        guard isOn == true, let query = TidbitQuery(audiobook) else { return nil }
        return found[Self.key(for: query)]
    }

    // MARK: - Looking

    /// Finds what there is around `audiobook`, unless it is known. One audiobook at a time: the on-device
    /// model has one answer in it at once, and Wikipedia is not to be hurried.
    @discardableResult
    func look(around audiobook: AudiobookModel) -> Task<Void, Never>? {
        guard isOn == true, var query = TidbitQuery(audiobook) else { return nil }
        let key = Self.key(for: query)
        let mind = mind()
        let kept = kept(key)
        if let kept, found[key] == nil { found[key] = kept.tidbits }
        // Without anyone to read the articles there is nothing more to get.
        if let kept, !kept.isStale, kept.tidbits.isWritten || mind == nil { return nil }
        guard looking.insert(key).inserted else { return nil }

        query.others = LibraryEntry.others(by: query.authors.map { LibraryPerson(role: .author, name: $0) }, than: audiobook).map(\.title)
        let finder = TidbitFinder(query: query, mind: mind)
        let isFirst = kept == nil
        let earlier = last
        let task = Task {
            await earlier?.value
            defer { looking.remove(key) }
            guard isOn == true, !Task.isCancelled else { return }
            do {
                let tidbits = try await finder.find { [weak self] tidbits in
                    // What is already on screen is not taken back while it is looked for again.
                    if isFirst, self?.isOn == true { self?.found[key] = tidbits }
                }
                guard isOn == true else { return }
                found[key] = tidbits
                keep(tidbits, as: key)
            } catch {
                Log.tidbits.error("Nothing found: \(error.localizedDescription)")
                // The names are worth keeping even when nobody could read the articles just now.
                if isFirst, isOn == true, let partial = found[key] { keep(partial, as: key) }
            }
        }
        last = task
        return task
    }

    // MARK: - On this device

    private struct Kept: Codable {
        let date: Date
        let tidbits: Tidbits

        /// Articles grow, and a book nobody wrote about may get one.
        var isStale: Bool { date.timeIntervalSinceNow < -(tidbits.isEmpty ? 14 : 90) * 24 * 3600 }
    }

    private static func key(for query: TidbitQuery) -> String {
        let names = [query.language, query.titles.first ?? ""] + query.authors + ["|"] + query.narrators
        return SHA256.hash(data: Data(names.joined(separator: "\n").utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    private func file(_ key: String) -> URL { folder.appending(path: "\(key).json") }

    private func kept(_ key: String) -> Kept? {
        (try? Data(contentsOf: file(key))).flatMap { try? JSONDecoder().decode(Kept.self, from: $0) }
    }

    private func keep(_ tidbits: Tidbits, as key: String) {
        guard let data = try? JSONEncoder().encode(Kept(date: Date(), tidbits: tidbits)) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: file(key), options: .atomic)
    }

    #if DEBUG
    /// For previews and UI tests: `tidbits` as if they had been found.
    func show(_ tidbits: Tidbits, around audiobook: AudiobookModel) {
        isOn = true
        guard let query = TidbitQuery(audiobook) else { return }
        found[Self.key(for: query)] = tidbits
        keep(tidbits, as: Self.key(for: query))
    }
    #endif
}

extension TidbitQuery {
    /// Nil without a title and an author to go by.
    @MainActor
    init?(_ audiobook: AudiobookModel) {
        let titles = [audiobook.title, audiobook.hardcover?.title].compactMap { $0 }.filter { !$0.isEmpty }
        let authors = Self.authors(in: audiobook.author ?? "")
        guard audiobook.title?.isEmpty == false, !authors.isEmpty else { return nil }
        self.init(
            titles: titles, authors: authors, narrators: audiobook.narrators,
            language: Bundle.main.preferredLocalizations.first
                .flatMap { Locale(identifier: $0).language.languageCode?.identifier } ?? "en"
        )
    }

    /// Everyone the credit names. "Verne, Jules" is one person, the last name first.
    static func authors(in credit: String) -> [String] {
        let names = LibraryPerson.names(in: credit)
        if names.count == 2, credit.contains(","), !names[0].contains(" "), names[1].split(separator: " ").count <= 2 {
            return ["\(names[1]) \(names[0])"]
        }
        return names
    }
}
