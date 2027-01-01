import Foundation

/// The highlights of the last version that had any, shown once after an update.
///
/// Rewritten with each version worth presenting; one with only fixes leaves this as it is, and
/// nothing shows. The full list of changes is in `CHANGELOG.md`.
enum WhatsNew {
    /// The version these highlights present, which may be older than the app's.
    static let version = "2.1"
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
                symbol: RecapEntry.plot.symbol,
                title: NSLocalizedString("Follow the plotlines", comment: "What's New 2.1: title"),
                detail: NSLocalizedString(
                    "What the story left open and what it answered, chapter by chapter. Never before you have heard it.",
                    comment: "What's New 2.1: plotlines"
                )
            ),
            Highlight(
                symbol: RecapEntry.lately.symbol,
                title: NSLocalizedString("Lost track?", comment: "What's New 2.1: title"),
                detail: NSLocalizedString(
                    "The last five minutes in a few sentences, then your audiobook goes on.",
                    comment: "What's New 2.1: I Lost Track"
                )
            ),
            Highlight(
                symbol: RecapEntry.story.symbol,
                title: NSLocalizedString("The summary, from the player", comment: "What's New 2.1: title"),
                detail: NSLocalizedString(
                    """
                    A button at the top of the player opens the story, its characters and your questions. \
                    For audiobooks without chapters too.
                    """,
                    comment: "What's New 2.1: the summary's button"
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
