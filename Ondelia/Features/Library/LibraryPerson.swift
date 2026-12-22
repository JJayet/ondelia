import Foundation

/// An author or a narrator the Library can be narrowed to.
struct LibraryPerson: Hashable, Identifiable {
    enum Role: CaseIterable, Hashable {
        case author, narrator
    }

    /// A person and how many audiobooks are theirs.
    struct Listing: Identifiable {
        let person: LibraryPerson
        var count: Int
        var id: LibraryPerson { person }
    }

    let role: Role
    let name: String
    var id: Self { self }

    /// Everyone a credit names: "Neil Gaiman, Terry Pratchett".
    static func names(in credit: String) -> [String] {
        credit.split(whereSeparator: { ",;&".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    func matches(author: String?, narrator: String?) -> Bool {
        let credit = role == .author ? author : narrator
        let wanted = Self.folded(name)
        return Self.names(in: credit ?? "").contains { Self.folded($0) == wanted }
    }

    /// Everyone in `credits`, one per audiobook, by name. Spellings that differ in case or accents
    /// only are one person, under the first one met.
    static func listings(_ role: Role, credits: [String]) -> [Listing] {
        var found: [String: Listing] = [:]
        for credit in credits {
            let names = Dictionary(names(in: credit).map { (folded($0), $0) }) { first, _ in first }
            for (key, name) in names {
                found[key, default: Listing(person: LibraryPerson(role: role, name: name), count: 0)].count += 1
            }
        }
        return found.values.sorted { $0.person.name.localizedStandardCompare($1.person.name) == .orderedAscending }
    }

    private static func folded(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}
