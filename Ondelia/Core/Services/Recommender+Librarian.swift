import Foundation

extension Recommender {
    /// Who speaks on the Libraire screen: one warm, cosy bookseller. The model takes on the
    /// voice; without the model, these lines stand in.
    enum Librarian {
        static var name: String {
            NSLocalizedString("The Librarian", comment: "Recommendations: who speaks, the bookseller")
        }

        /// For the model, which follows English instructions best; it answers in the listener's language.
        static let voice = """
            You are the Librarian: a warm, cosy bookseller in a small shop that smells of paper and \
            tea. You are gentle and attentive, glad to see the listener, and you speak like a friend \
            leaning over the counter: simply, kindly, with a little wonder for stories.
            """

        /// The opening line when the model does not speak.
        static var greeting: String {
            NSLocalizedString("I pulled a few from the shelves for you.", comment: "Recommendations: the Librarian's opening line")
        }

        /// A genre the pick shares with a book played: the genre, then the book.
        static func sharedGenre(_ genre: String, with book: String) -> String {
            String(
                format: NSLocalizedString(
                    "You enjoyed %2$@? This one shares its %1$@ side.",
                    comment: "Recommendations: the Librarian; a genre, then a book the listener played"
                ),
                genre,
                book
            )
        }

        /// No shared genre to name.
        static var changeOfAuthor: String {
            NSLocalizedString("A new voice I think you'll like.", comment: "Recommendations: the Librarian; no shared genre to name")
        }
    }

    /// One turn of the conversation, as the model reads it back.
    struct Exchange {
        let request: String
        let reply: String
    }

    /// An answer the model offers the listener, and the words that find books for it.
    struct Suggestion: Hashable {
        let label: String
        /// Searched for in genres, titles and blurbs: "cozy", "cosy", "slice of life".
        let keywords: [String]
    }

    /// What the Librarian says, and the books it says it about.
    struct Reply {
        let intro: String
        let picks: [Pick]
        /// Answers the model suggests for the next turn; none without it.
        var suggestions: [Suggestion] = []
    }
}
