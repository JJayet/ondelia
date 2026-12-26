import Foundation

/// The highlights of the last version that had any, shown once after an update.
///
/// Rewritten with each version worth presenting; one with only fixes leaves this as it is, and
/// nothing shows. The full list of changes is in `CHANGELOG.md`.
enum WhatsNew {
    /// The version these highlights present, which may be older than the app's.
    static let version = "3.0"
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
                symbol: "sparkles",
                title: NSLocalizedString("Ask the Librarian", comment: "What's New 3.0: title"),
                detail: NSLocalizedString(
                    "Say how you feel. It answers with one audiobook, and why.", comment: "What's New 3.0: the Librarian"
                )
            ),
            Highlight(
                symbol: "clock.arrow.circlepath",
                title: NSLocalizedString("Find the thread again", comment: "What's New 3.0: title"),
                detail: NSLocalizedString(
                    "After some days away, hear about 30 seconds of the story so far.", comment: "What's New 3.0: the recap"
                )
            ),
            Highlight(
                symbol: "text.quote",
                title: NSLocalizedString("Behind the book", comment: "What's New 3.0: title"),
                detail: NSLocalizedString(
                    "Tidbits on the author, the characters and the narrator, from Wikipedia.", comment: "What's New 3.0: About the Book"
                )
            ),
            Highlight(
                symbol: "bookmark",
                title: NSLocalizedString("Books you want to read", comment: "What's New 3.0: title"),
                detail: NSLocalizedString(
                    "Keep them in one list, and Ondelia tells you when one arrives.", comment: "What's New 3.0: Want to Read"
                )
            ),
            Highlight(
                symbol: "person.crop.circle.badge.checkmark",
                title: NSLocalizedString("With your ChatGPT, if you like", comment: "What's New 3.0: title"),
                detail: NSLocalizedString(
                    "Your own plan answers for the Librarian, finds tidbits and writes the recaps. Sign in from Settings.", comment: "What's New 3.0: ChatGPT"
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
