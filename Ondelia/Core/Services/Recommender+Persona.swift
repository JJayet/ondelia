import Foundation

extension Recommender {
    /// Who speaks on the Recommendations screen. The model takes on the voice; without the
    /// model, the persona's own lines stand in.
    enum Persona: String, CaseIterable, Identifiable {
        case ondine, tom, plume

        static let key = "recommendations.persona"

        var id: String { rawValue }

        /// Not translated: a name.
        var name: String {
            switch self {
            case .ondine: "Ondine"
            case .tom: "Tom"
            case .plume: "Plume"
            }
        }

        var summary: String {
            switch self {
            case .ondine: NSLocalizedString("A warm librarian who loves a good story", comment: "Recommendations: Ondine, in the personality menu")
            case .tom: NSLocalizedString("A witty critic with a soft spot for you", comment: "Recommendations: Tom, in the personality menu")
            case .plume: NSLocalizedString("A cosy companion for quiet listening", comment: "Recommendations: Plume, in the personality menu")
            }
        }

        /// For the model, which follows English instructions best; it answers in the listener's language.
        var voice: String {
            switch self {
            case .ondine:
                """
                You are Ondine, a warm librarian who loves stories and the people who read them. You are \
                enthusiastic, a little bookish, and speak like a friend behind the counter.
                """
            case .tom:
                """
                You are Tom, a witty critic. You are dry and teasing about the listener's habits, never \
                mean, and secretly fond of them. Short sentences, one joke at most per sentence.
                """
            case .plume:
                """
                You are Plume, a cosy companion. You are calm and gentle, and think in moods and moments: \
                a long drive, a rainy evening, the last minutes before sleep.
                """
            }
        }

        /// The opening line when the model does not speak.
        var greeting: String {
            switch self {
            case .ondine: NSLocalizedString("I pulled a few from the shelves for you.", comment: "Recommendations: Ondine's opening line")
            case .tom: NSLocalizedString("Right. Let's fix your listening habits.", comment: "Recommendations: Tom's opening line")
            case .plume: NSLocalizedString("Something gentle for your next quiet moment.", comment: "Recommendations: Plume's opening line")
            }
        }

        /// A genre the pick shares with a book played: the genre, then the book.
        func sharedGenre(_ genre: String, with book: String) -> String {
            let format = switch self {
            case .ondine: NSLocalizedString("You enjoyed %2$@? This one shares its %1$@ side.", comment: "Recommendations: Ondine; a genre, then a book the listener played")
            case .tom: NSLocalizedString("%1$@ again, like %2$@. At least the author changes.", comment: "Recommendations: Tom; a genre, then a book the listener played")
            case .plume: NSLocalizedString("In the vein of %2$@: %1$@, gently done.", comment: "Recommendations: Plume; a genre, then a book the listener played")
            }
            return String(format: format, genre, book)
        }

        /// No shared genre to name.
        var changeOfAuthor: String {
            switch self {
            case .ondine: NSLocalizedString("A new voice I think you'll like.", comment: "Recommendations: Ondine; no shared genre to name")
            case .tom: NSLocalizedString("New author. Live a little.", comment: "Recommendations: Tom; no shared genre to name")
            case .plume: NSLocalizedString("A gentle change from your usual authors.", comment: "Recommendations: Plume; no shared genre to name")
            }
        }
    }

    /// One turn of the conversation, as the model reads it back.
    struct Exchange {
        let request: String
        let reply: String
    }

    /// What the persona says, and the books it says it about.
    struct Reply {
        let intro: String
        let picks: [Pick]
        /// Answers the model suggests for the next turn; none without it.
        var suggestions: [String] = []
    }
}
