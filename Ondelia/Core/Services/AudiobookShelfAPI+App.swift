import AudiobookShelfClient
import Foundation
import LibraryModels
import Playback

/// What the client package leaves to the apps: words for the listener, and the steps between its
/// types and their own.

extension AudiobookShelfAPI.Failure: @retroactive LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .invalidServer:
            return NSLocalizedString(
                "That server address is not valid.",
                comment: "AudiobookShelf: malformed server URL"
            )
        case .badCredentials:
            return NSLocalizedString(
                "AudiobookShelf rejected the sign-in. Check your username and password.",
                comment: "AudiobookShelf authentication failure"
            )
        case .ssoAddressNotAllowed:
            return String(
                format: NSLocalizedString(
                    "This server does not allow single sign-on from Ondelia yet. Its administrator has to add %@ to the allowed mobile redirect URIs, in the server's authentication settings.",
                    comment: "AudiobookShelf single sign-on: the server refuses the app's address, %@ is that address"
                ),
                AudiobookShelfAPI.ssoRedirectURI
            )
        case .ssoRefused:
            return NSLocalizedString(
                "The sign-in was refused. Ask the server's administrator whether your account can use it.",
                comment: "AudiobookShelf single sign-on failure"
            )
        case .http(401), .http(403):
            return NSLocalizedString(
                "The server no longer accepts this sign-in. Sign in again in Settings, under AudiobookShelf.",
                comment: "AudiobookShelf: saved token refused"
            )
        case .http(let code):
            return String(
                format: NSLocalizedString(
                    "AudiobookShelf returned an error (%d).",
                    comment: "AudiobookShelf HTTP failure, %d is the status code"
                ),
                code
            )
        case .unexpectedResponse:
            return NSLocalizedString(
                "The server did not answer like an AudiobookShelf server.",
                comment: "AudiobookShelf undecodable response"
            )
        }
    }
}

extension AudiobookShelfAPI {
    /// What to tell someone who is signing in. A refusal that is not about the password comes from what stands in
    /// front of the server, and "sign in again" would send them to the screen they are on.
    static func signInMessage(for error: any Error) -> String {
        guard case .http(let code)? = error as? Failure, code == 401 || code == 403 else {
            return error.localizedDescription
        }
        return String(
            format: NSLocalizedString(
                "The server refused the request (%d). If it is behind a reverse proxy, add the headers the proxy asks for under Custom Headers.",
                comment: "AudiobookShelf sign-in: refused before the password was read, %d is the status code"
            ),
            code
        )
    }
}

extension AudiobookShelfAPI.Series {
    var hiddenKind: HiddenServerEntryModel.Kind { isServerCollection ? .collection : .series }
}

extension AudiobookShelfAPI.LocalSession {
    init(
        _ session: ListeningSessionModel,
        item: String,
        position: Double,
        duration: Double,
        timeZone: TimeZone = .current
    ) {
        self.init(
            id: session.id,
            title: session.title,
            author: session.author,
            listenedFrom: session.startedAt,
            seconds: session.seconds,
            item: item,
            position: position,
            duration: duration,
            timeZone: timeZone
        )
    }
}

extension AudiobookTrack {
    init(_ track: AudiobookShelfAPI.StreamTrack) {
        self.init(url: track.url, start: track.start, duration: track.duration, httpHeaders: track.httpHeaders)
    }
}
