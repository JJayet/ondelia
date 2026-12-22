import Foundation

/// Streaming a book and keeping its listening position in step with the server.
extension AudiobookShelfAPI {
    /// What playing an item needs: its audio files on the book's timeline, its chapters, and
    /// enough metadata to give it a library entry.
    struct PlaybackItem: Decodable {
        struct Media: Decodable {
            struct Track: Decodable {
                let startOffset: Double
                let duration: Double
                /// A server path, "/api/items/<id>/file/<ino>".
                let contentUrl: String
            }
            struct Chapter: Decodable {
                let start: Double
                let end: Double
                let title: String?
            }
            struct Metadata: Decodable {
                struct Author: Decodable { let name: String }
                let title: String?
                let authors: [Author]?
                let narrators: [String]?
            }
            let duration: Double?
            let tracks: [Track]?
            let chapters: [Chapter]?
            let metadata: Metadata
        }
        let id: String
        let media: Media

        var author: String? {
            let names = media.metadata.authors?.map(\.name).joined(separator: ", ")
            return names?.isEmpty == false ? names : nil
        }

        var narrator: String? {
            let names = media.metadata.narrators?.joined(separator: ", ")
            return names?.isEmpty == false ? names : nil
        }
    }

    /// The server's record of how far into an item the user is.
    struct MediaProgress: Decodable, Equatable {
        let currentTime: Double
        let isFinished: Bool
        /// Milliseconds since 1970, on the server's clock.
        let lastUpdate: Double

        var updatedAt: Date { Date(timeIntervalSince1970: lastUpdate / 1000) }
    }

    static func playbackItem(server: URL, token: String, item: String) async throws -> PlaybackItem {
        let url = server.appending(path: "api/items/\(item)")
            .appending(queryItems: [URLQueryItem(name: "expanded", value: "1")])
        return try await send(authorized(url, token: token), as: PlaybackItem.self)
    }

    /// A track's streaming address. The server path is joined under the server's own path, so
    /// a server behind a reverse proxy at "/abs" still resolves.
    static func streamURL(server: URL, contentPath: String) -> URL {
        server.appending(path: contentPath.hasPrefix("/") ? String(contentPath.dropFirst()) : contentPath)
    }

    /// The item's audio on its timeline, ready for the player.
    ///
    /// A session's token runs out after about an hour and the player sends its headers with
    /// every range it asks for, so a book would stop mid-listen. The server serves the files of
    /// an open playback session without a token instead, which is how its own apps stream. That
    /// session lasts until the server restarts or forgets it; the player then asks here again.
    static func streamTracks(server: URL, token: String, item: String) async throws -> [AudiobookTrack] {
        guard AudiobookShelfAuthenticator.shared.expires(token) else {
            let playback = try await playbackItem(server: server, token: token, item: item)
            let headers = AudiobookShelfHeaders.headers(for: server).merging(["Authorization": "Bearer \(token)"]) { $1 }
            return (playback.media.tracks ?? []).map { track in
                AudiobookTrack(
                    url: streamURL(server: server, contentPath: track.contentUrl),
                    start: track.startOffset,
                    duration: track.duration,
                    httpHeaders: headers
                )
            }
        }
        let session = try await openPlaybackSession(server: server, token: token, item: item)
        let headers = AudiobookShelfHeaders.headers(for: server)
        return session.audioTracks.map { track in
            AudiobookTrack(
                url: server.appending(path: "public/session/\(session.id)/track/\(track.index)"),
                start: track.startOffset,
                duration: track.duration,
                httpHeaders: headers
            )
        }
    }

    struct OpenPlaybackSession: Decodable {
        struct Track: Decodable {
            let index: Int
            let startOffset: Double
            let duration: Double
        }
        let id: String
        let audioTracks: [Track]
    }

    /// Opens a playback session, which closes the one this device had open before. It records no
    /// listening by itself: `syncLocalSessions` sends the app's own log.
    private static func openPlaybackSession(server: URL, token: String, item: String) async throws -> OpenPlaybackSession {
        struct Body: Encodable {
            struct Device: Encodable {
                let deviceId: String
                let clientName: String
                let clientVersion: String?
            }
            let deviceInfo: Device
            let mediaPlayer: String
            /// The original files, never a transcode: AVFoundation plays what the app imports.
            let forceDirectPlay: Bool
        }
        var request = authorized(server.appending(path: "api/items/\(item)/play"), token: token)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(Body(
            deviceInfo: .init(
                deviceId: deviceID,
                clientName: "Ondelia",
                clientVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            ),
            mediaPlayer: "AVPlayer",
            forceDirectPlay: true
        ))
        return try await send(request, as: OpenPlaybackSession.self)
    }

    /// A made-up id that tells this device's playback sessions from the listener's others: the
    /// server closes a device's previous session when it opens the next.
    private static var deviceID: String {
        let key = "audiobookshelf.deviceID"
        if let known = UserDefaults.standard.string(forKey: key) { return known }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: key)
        return id
    }

    /// Nil when the user has never played the item.
    static func progress(
        server: URL,
        token: String,
        item: String,
        timeout: TimeInterval = 20
    ) async throws -> MediaProgress? {
        var request = authorized(server.appending(path: "api/me/progress/\(item)"), token: token)
        request.timeoutInterval = timeout
        do {
            return try await send(request, as: MediaProgress.self)
        } catch Failure.http(404) {
            return nil
        }
    }

    /// The items the user has finished, from their progress records.
    static func finishedItems(server: URL, token: String) async throws -> Set<String> {
        struct Me: Decodable {
            struct Progress: Decodable {
                let libraryItemId: String
                let isFinished: Bool
            }
            let mediaProgress: [Progress]
        }
        let me = try await send(authorized(server.appending(path: "api/me"), token: token), as: Me.self)
        return Set(me.mediaProgress.filter(\.isFinished).map(\.libraryItemId))
    }

    static func updateProgress(
        server: URL,
        token: String,
        item: String,
        currentTime: Double,
        duration: Double,
        isFinished: Bool
    ) async throws {
        var request = authorized(server.appending(path: "api/me/progress/\(item)"), token: token)
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let fraction = duration > 0 ? min(max(currentTime / duration, 0), 1) : 0
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "currentTime": currentTime,
            "duration": duration,
            "progress": isFinished ? 1 : fraction,
            "isFinished": isFinished
        ])
        let (_, response) = try await data(for: request)
        try check(response)
    }
}
