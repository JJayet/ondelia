import Foundation

/// The names of a story as its notes write them, to write them the same in its transcript: who sums a chapter up
/// often knows that "Hecla", as a machine heard it, is "Hekla".
struct StoryNames: Equatable, Sendable {
    /// By how they sound.
    private let spellings: [String: String]
    /// Right as they are.
    private let settled: Set<String>

    /// `people` are the characters, and the names the listener put right: they win over the notes.
    init(people: [String], notes: [String]) {
        let people = people.flatMap { Self.capitals(among: Self.words(in: $0)) }
        let others = notes.flatMap { Self.capitals(among: Self.words(in: $0)) }
        let sure = Set(people.map(Self.sound))
        spellings = Dictionary((people + others).map { (Self.sound(of: $0), $0) }) { first, _ in first }
        // Written in two ways in the notes, nobody knows which one is right.
        settled = Set(people + others.filter { !sure.contains(Self.sound(of: $0)) })
    }

    /// The names `sentences` write in another way. Their first words are left out: they have a capital, name or not.
    func misheard(in sentences: [String]) -> [NameFix] {
        guard !spellings.isEmpty else { return [] }
        let heard = Set(sentences.flatMap { Self.capitals(among: Self.words(in: $0).dropFirst()) })
        return heard.subtracting(settled).sorted().compactMap { word in
            spellings[Self.sound(of: word)].map { NameFix(heard: word, written: $0) }
        }
    }

    private static func words(in text: String) -> [Substring] { text.split { !$0.isLetter } }

    private static func capitals(among words: some Sequence<Substring>) -> [String] {
        words.filter { $0.count > 2 && $0.first?.isUppercase == true }.map(String.init)
    }

    /// The same for "Hecla" and "Hekla", "Sofie" and "Sophie", "Thorfin" and "Thorfinn", and not for "Martin" and
    /// "Martine", who are two people.
    static func sound(of name: String) -> String {
        sounds.reduce(name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)) { name, sound in
            name.replacingOccurrences(of: sound.written, with: sound.said, options: .regularExpression)
        }
    }

    private static let sounds: [(written: String, said: String)] = [
        ("ph", "f"), ("ck", "k"), ("qu?", "k"), ("c(?=[eiy])", "s"), ("c(?!h)", "k"), ("x", "ks"), ("z", "s"), ("y", "i"),
        ("(?<=[^cs])h", ""), ("([^aeiou])\\1+", "$1")
    ]
}
