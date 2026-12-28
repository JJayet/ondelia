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
                title: NSLocalizedString("A whole new design", comment: "What's New 2.0: title"),
                detail: NSLocalizedString(
                    "The whole app is redrawn: calmer, smoother, and in the color you choose.",
                    comment: "What's New 2.0: the design"
                )
            ),
            Highlight(
                symbol: "sparkles",
                title: NSLocalizedString("An intelligent Librarian", comment: "What's New 2.0: title"),
                detail: NSLocalizedString(
                    "Say how you feel, and it finds your next audiobook. With Apple Intelligence, or your ChatGPT.",
                    comment: "What's New 2.0: the Librarian"
                )
            ),
            Highlight(
                symbol: "text.quote",
                title: NSLocalizedString("Behind the book", comment: "What's New 2.0: title"),
                detail: NSLocalizedString(
                    "Tidbits on the author, the characters and the narrator, from Wikipedia.",
                    comment: "What's New 2.0: About the Book"
                )
            ),
            Highlight(
                symbol: "clock.arrow.circlepath",
                title: NSLocalizedString("Find the thread again", comment: "What's New 2.0: title"),
                detail: NSLocalizedString(
                    """
                    A summary of the story in about 30 seconds, its characters, and answers to your questions. \
                    Never what comes next.
                    """,
                    comment: "What's New 2.0: the recap"
                )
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
