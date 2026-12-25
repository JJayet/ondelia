import Foundation

/// The highlights of the last version that had any, shown once after an update.
///
/// Rewritten with each version worth presenting; one with only fixes leaves this as it is, and
/// nothing shows. The full list of changes is in `CHANGELOG.md`.
enum WhatsNew {
    /// The version these highlights present, which may be older than the app's.
    static let version = "2.0"
    static let seenKey = "whatsNew.seen"

    struct Highlight: Identifiable {
        let symbol: String
        let title: String
        let detail: String
        var id: String { symbol }
    }

    static var highlights: [Highlight] {
        [
            Highlight(
                symbol: "paintpalette",
                title: NSLocalizedString("Your color, everywhere", comment: "What's New 2.0: title"),
                detail: NSLocalizedString("Eight colors for the whole app, and seven icons. Choose yours in Settings.", comment: "What's New 2.0: colors and icons")
            ),
            Highlight(
                symbol: "books.vertical",
                title: NSLocalizedString("A calmer Library", comment: "What's New 2.0: title"),
                detail: NSLocalizedString("The book you are listening to comes first, then the others in progress.", comment: "What's New 2.0: the Library")
            ),
            Highlight(
                symbol: "book.closed",
                title: NSLocalizedString("A page for each book", comment: "What's New 2.0: title"),
                detail: NSLocalizedString("Chapters, summary, series and details, one under the other.", comment: "What's New 2.0: the book page")
            ),
            Highlight(
                symbol: "play.circle",
                title: NSLocalizedString("The chapter first", comment: "What's New 2.0: title"),
                detail: NSLocalizedString("The player always shows the chapter and its time left. Tap its name for chapters and bookmarks.", comment: "What's New 2.0: the player")
            ),
            Highlight(
                symbol: "text.badge.plus",
                title: NSLocalizedString("Whole collections in Up Next", comment: "What's New 2.0: title"),
                detail: NSLocalizedString("Add a collection in one go. It stays together, and you can move it as one.", comment: "What's New 2.0: Up Next")
            )
        ]
    }

    /// Pure: whether to show the highlights at launch. Someone who has not been through the
    /// welcome screen is new here, and to them nothing is.
    static func shouldShow(seen: String?, isNewListener: Bool) -> Bool {
        !isNewListener && seen != version
    }

    /// UI tests and screenshots start on the library, unless they ask for this.
    static var suppressed: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("--uitesting") && !arguments.contains("--show-whats-new")
    }
}
