import Foundation
import LibraryModels
import SwiftData

// MARK: - What opens the app on something

extension MainTabView {
    /// Shows an audiobook in the player, moved to `position` when one is given.
    func openBook(_ id: UUID, at position: TimeInterval? = nil) {
        selectedTab = "library"
        var descriptor = FetchDescriptor<AudiobookModel>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        guard let book = try? SwiftDataController.shared.context.fetch(descriptor).first else { return }
        globalAudioManager.loadAudiobook(book)
        if let position { globalAudioManager.seek(to: position) }
        playerRouter.present(book)
    }

    func follow(_ url: URL) {
        // "Open in Ondelia" from Files, Mail or AirDrop hands over a file URL.
        guard !url.isFileURL else {
            selectedTab = "library"
            AudiobookManager.shared.handleImportRequest(urls: [url])
            return
        }
        // "isora" is the app's former name: links made then still open.
        guard let scheme = url.scheme?.lowercased(), ["ondelia", "isora"].contains(scheme) else { return }
        switch url.host {
        case "player":
            selectedTab = "library"
            Task {
                // From the widget, the app may only just be opening, and the audiobook may be a finished one.
                guard let book = await PlaybackCommands.loadedBook(activatesSession: false) else { return }
                playerRouter.present(book)
            }
        case "resume":
            // The watch complication's "Resume": the loaded book, else the last one played.
            selectedTab = "library"
            Task {
                guard let book = await PlaybackCommands.loadedBook() else { return }
                globalAudioManager.resumePlayback()
                playerRouter.present(book)
            }
        default:
            return
        }
    }
}

/// The one activity type the watch publishes and the phone continues.
enum WatchHandoff {
    static let activityType = "io.jayet.Isora.listening"
    static let bookIDKey = "bookID"
    static let positionKey = "position"

    static func bookID(from userInfo: [AnyHashable: Any]?) -> UUID? {
        guard let raw = userInfo?[bookIDKey] as? String else { return nil }
        return UUID(uuidString: raw)
    }
}
