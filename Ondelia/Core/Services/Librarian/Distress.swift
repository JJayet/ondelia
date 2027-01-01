import Foundation

/// A listener who says they want to die or to hurt themselves gets this answer at once, and never one a
/// model wrote. Only what is said of oneself counts: "a story about suicide" is a request like another.
enum Distress {
    static func isVoiced(in message: String) -> Bool {
        let text = message
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "’", with: "'")
        return phrases.contains { text.contains($0) }
    }

    /// Without accents, as `isVoiced` reads them.
    private static let phrases = [
        "envie de mourir", "je veux mourir", "je voudrais mourir", "me suicider", "envie d'en finir avec la vie",
        "en finir avec ma vie", "je veux en finir", "envie de me faire du mal", "veux me faire du mal", "envie de me tuer",
        "veux me tuer", "vais me tuer", "plus envie de vivre", "veux plus vivre", "j'ai des idees suicidaires",
        "j'ai des idees noires", "want to die", "wanna die", "kill myself", "killing myself", "end my life",
        "want to hurt myself", "hurting myself", "want to harm myself", "harming myself", "i self-harm",
        "don't want to live", "don't want to be alive", "i'm suicidal", "i am suicidal", "feel suicidal", "feeling suicidal"
    ]

    /// Calls the number `answer` gives. Nil where it gives none.
    static func helpline(region: Locale.Region? = Locale.current.region) -> URL? {
        region == .france ? URL(string: "tel:3114") : nil
    }

    /// Whether an answer invites to call it: a model can hear distress in words that `isVoiced` does not know.
    static func givesNumber(_ answer: String) -> Bool { answer.contains("3114") }

    /// "3114" is France's suicide prevention line: free, day and night.
    static func answer(region: Locale.Region? = Locale.current.region) -> String {
        region == .france
            ? NSLocalizedString(
                "What you’re telling me matters. Please talk to someone now: call 3114, free, day and night, or someone close to you. The books can wait.",
                comment: "The Librarian, in France, to a listener who speaks of suicide or of hurting themselves"
            )
            : NSLocalizedString(
                "What you’re telling me matters. Please talk to someone now: a crisis line where you live, or someone close to you. The books can wait.",
                comment: "The Librarian to a listener who speaks of suicide or of hurting themselves"
            )
    }
}
