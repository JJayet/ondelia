import Foundation

/// What a server knows about its user: finished items and bookmarks.
extension AudiobookShelfAPI {
    public struct ServerBookmark: Decodable, Equatable, Sendable {
        public let libraryItemId: String
        public let time: Double
        public let title: String
    }

    public struct Me: Decodable, Sendable {
        public struct Progress: Decodable, Sendable {
            public let libraryItemId: String
            public let isFinished: Bool
        }
        public let mediaProgress: [Progress]
        public let bookmarks: [ServerBookmark]?

        public var finishedItems: Set<String> { Set(mediaProgress.filter(\.isFinished).map(\.libraryItemId)) }
    }

    public static func me(server: URL, token: String) async throws -> Me {
        try await send(authorized(server.appending(path: "api/me"), token: token), as: Me.self)
    }

    /// Adds a bookmark, or renames the one at that very time.
    public static func saveBookmark(server: URL, token: String, item: String, time: Double, title: String) async throws {
        struct Body: Encodable {
            let time: Double
            let title: String
        }
        var request = authorized(server.appending(path: "api/me/item/\(item)/bookmark"), token: token)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(Body(time: time, title: title))
        let (_, response) = try await data(for: request)
        try check(response)
    }

    /// One that is already gone counts as removed.
    public static func removeBookmark(server: URL, token: String, item: String, time: Double) async throws {
        // "60", not "60.0": older servers compare what is in the path with what they stored.
        let path = time == time.rounded() ? String(Int(time)) : String(time)
        var request = authorized(server.appending(path: "api/me/item/\(item)/bookmark/\(path)"), token: token)
        request.httpMethod = "DELETE"
        let (_, response) = try await data(for: request)
        do {
            try check(response)
        } catch Failure.http(404) {}
    }
}
