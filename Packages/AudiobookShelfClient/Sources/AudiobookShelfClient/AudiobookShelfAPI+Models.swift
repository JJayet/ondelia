import Foundation

extension AudiobookShelfAPI {
    public struct Library: Decodable, Identifiable, Hashable, Sendable {
        public let id: String
        public let name: String
        public let mediaType: String
    }

    /// A book's place in one series. `sequence` is free text: "1", "1.5", "Prequel".
    public struct SeriesSequence: Codable, Hashable, Sendable {
        public let id: String
        public let name: String?
        public let sequence: String?
    }

    public struct Item: Codable, Identifiable, Hashable, Sendable {
        public struct Media: Codable, Hashable, Sendable {
            public struct Metadata: Codable, Hashable, Sendable {
                public struct Author: Codable, Hashable, Sendable { public let name: String }
                public let title: String?
                /// Filled by the minified item list.
                public let authorName: String?
                /// Filled by search, which returns expanded items instead.
                public let authors: [Author]?
                /// "Name, Other": filled by the minified item list; search lists `narrators` instead.
                public let narratorName: String?
                /// "Name #1, Other #2", filled by the minified item list.
                public let seriesName: String?
                /// The series this book was fetched through, when it was: filtering by series
                /// fills it. Expanded items list every series instead, and the first one is kept.
                public let series: SeriesSequence?
                /// The publisher's blurb, without its HTML and cut short, and the server's genres: what the
                /// Librarian reads. Cut, as the catalogue's disk cache keeps it for every book.
                public let description: String?
                public let genres: [String]?

                private enum CodingKeys: String, CodingKey {
                    case title, authorName, authors, narratorName, narrators, seriesName, series, description, genres
                }

                public init(from decoder: any Decoder) throws {
                    let container = try decoder.container(keyedBy: CodingKeys.self)
                    title = try container.decodeIfPresent(String.self, forKey: .title)
                    authorName = try container.decodeIfPresent(String.self, forKey: .authorName)
                    authors = try? container.decodeIfPresent([Author].self, forKey: .authors)
                    narratorName = (try? container.decodeIfPresent(String.self, forKey: .narratorName))
                        ?? (try? container.decodeIfPresent([String].self, forKey: .narrators))?.joined(separator: ", ")
                    seriesName = try? container.decodeIfPresent(String.self, forKey: .seriesName)
                    series = (try? container.decodeIfPresent(SeriesSequence.self, forKey: .series))
                        ?? (try? container.decodeIfPresent([SeriesSequence].self, forKey: .series))?.first
                    description = (try? container.decodeIfPresent(String.self, forKey: .description)).map {
                        String($0.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression).prefix(300))
                    }
                    genres = try? container.decodeIfPresent([String].self, forKey: .genres)
                }

                /// For the catalogue's disk cache; reads back through `init(from:)`.
                public func encode(to encoder: any Encoder) throws {
                    var container = encoder.container(keyedBy: CodingKeys.self)
                    try container.encodeIfPresent(title, forKey: .title)
                    try container.encodeIfPresent(authorName, forKey: .authorName)
                    try container.encodeIfPresent(authors, forKey: .authors)
                    try container.encodeIfPresent(narratorName, forKey: .narratorName)
                    try container.encodeIfPresent(seriesName, forKey: .seriesName)
                    try container.encodeIfPresent(series, forKey: .series)
                    try container.encodeIfPresent(description, forKey: .description)
                    try container.encodeIfPresent(genres, forKey: .genres)
                }
            }
            public let metadata: Metadata
            public let duration: Double?
        }

        /// Present when the list was asked to fold series: this entry stands for the series.
        public struct CollapsedSeries: Codable, Hashable, Sendable {
            public let id: String
            public let name: String
            public let numBooks: Int
        }

        public let id: String
        public let media: Media
        public let collapsedSeries: CollapsedSeries?
        /// When the server got the book, in milliseconds since 1970.
        public var addedAt: Double?
        /// The book's files, in bytes: what a download will weigh when the server zips it
        /// without saying.
        public var size: Int64?

        public var dateAdded: Date { Date(timeIntervalSince1970: (addedAt ?? 0) / 1000) }

        public var title: String { media.metadata.title ?? "" }

        public var author: String? {
            if let name = media.metadata.authorName, !name.isEmpty { return name }
            let names = media.metadata.authors?.map(\.name).joined(separator: ", ")
            return names?.isEmpty == false ? names : nil
        }

        public var narrator: String? {
            guard let name = media.metadata.narratorName, !name.isEmpty else { return nil }
            return name
        }

        public var sequence: String? {
            guard let sequence = media.metadata.series?.sequence, !sequence.isEmpty else { return nil }
            return sequence
        }

        /// Series order: by sequence the way Finder sorts numbers ("2" before "10"), books
        /// without one last, then by title.
        public static func bySequence(_ lhs: Item, _ rhs: Item) -> Bool {
            switch (lhs.sequence, rhs.sequence) {
            case let (left?, right?) where left != right:
                return left.localizedStandardCompare(right) == .orderedAscending
            case (.some, nil): return true
            case (nil, .some): return false
            default: return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            }
        }
    }

    public struct Series: Codable, Identifiable, Hashable, Sendable {
        public let id: String
        public let name: String
        /// Filled by the series list and search, in series order but without their sequence.
        public var books: [Item]?
        public var totalDuration: Double?
        /// A server collection, drawn as a series: a named, ordered list of books. Its books come
        /// with it, so nothing is fetched to open it.
        public var isCollection: Bool?

        public init(
            id: String, name: String, books: [Item]? = nil, totalDuration: Double? = nil, isCollection: Bool? = nil
        ) {
            self.id = id
            self.name = name
            self.books = books
            self.totalDuration = totalDuration
            self.isCollection = isCollection
        }

        public var isServerCollection: Bool { isCollection == true }
    }

    public struct Author: Decodable, Identifiable, Hashable, Sendable {
        public let id: String
        public let name: String
        public let numBooks: Int?
        public let imagePath: String?
    }

    public struct SearchResults: Equatable, Sendable {
        public var books: [Item] = []
        public var series: [Series] = []
        public var authors: [Author] = []

        public init() {}

        public var isEmpty: Bool { books.isEmpty && series.isEmpty && authors.isEmpty }
    }
}
