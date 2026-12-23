import Foundation

/// Listening time, as the server's statistics count it. The position alone (`updateProgress`)
/// leaves them at zero: they add up playback sessions. The app records its own, so they go up
/// the way the official app sends offline ones — keyed by id, so a session sent again after it
/// grew is updated rather than counted twice.
extension AudiobookShelfAPI {
    public struct LocalSession: Encodable, Equatable, Sendable {
        public let id: String
        public let libraryItemId: String
        public var mediaType = "book"
        public let displayTitle: String
        public let displayAuthor: String?
        public let duration: Double
        /// Local, in the server's numbering of play methods.
        public var playMethod = 3
        public var mediaPlayer = "Ondelia"
        /// The listener's day. The server only derives it, from its own clock, when this is missing.
        public let date: String
        public let dayOfWeek: String
        public let timeListening: Double
        public let startTime: Double
        /// The server takes it as the item's position when the session is newer than the
        /// position it holds.
        public let currentTime: Double
        /// Milliseconds since 1970.
        public let startedAt: Double
        public let updatedAt: Double

        public init(
            id: UUID,
            title: String,
            author: String?,
            listenedFrom start: Date,
            seconds: Double,
            item: String,
            position: Double,
            duration: Double,
            timeZone: TimeZone = .current
        ) {
            self.id = id.uuidString.lowercased()
            libraryItemId = item
            displayTitle = title
            displayAuthor = author
            self.duration = duration
            // English names and a fixed format: the server stores what the web client parses.
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.calendar = Calendar(identifier: .gregorian)
            formatter.timeZone = timeZone
            formatter.dateFormat = "yyyy-MM-dd"
            date = formatter.string(from: start)
            formatter.dateFormat = "EEEE"
            dayOfWeek = formatter.string(from: start)
            timeListening = seconds
            startTime = position
            currentTime = position
            startedAt = (start.timeIntervalSince1970 * 1000).rounded()
            updatedAt = ((start.timeIntervalSince1970 + seconds) * 1000).rounded()
        }
    }

    public struct LocalSessionResult: Decodable, Sendable {
        public let id: String
        public let success: Bool
        /// Whether the server took the session's position as the item's.
        public let progressSynced: Bool?
    }

    /// The server's verdict on each session; one it could not place fails alone.
    public static func syncLocalSessions(
        server: URL,
        token: String,
        sessions: [LocalSession]
    ) async throws -> [LocalSessionResult] {
        struct Body: Encodable { let sessions: [LocalSession] }
        struct Response: Decodable { let results: [LocalSessionResult] }
        var request = authorized(server.appending(path: "api/session/local-all"), token: token)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(Body(sessions: sessions))
        return try await send(request, as: Response.self).results
    }
}
