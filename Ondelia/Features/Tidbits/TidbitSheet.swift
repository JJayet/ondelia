import LibraryModels
import SwiftUI

/// Someone around an audiobook: who wrote it, who is in it, or who reads it.
struct TidbitSheet: View {
    enum Subject: Identifiable, Hashable {
        case author
        case character(String)
        case narrator(String)

        var id: String {
            switch self {
            case .author: "author"
            case .character(let id): "character-\(id)"
            case .narrator(let name): "narrator-\(name)"
            }
        }
    }

    let subject: Subject
    let audiobook: AudiobookModel
    private let store = BookTidbits.shared

    var body: some View {
        // Read here, and not handed over: lines keep coming while the sheet is open.
        let tidbits = store.tidbits(around: audiobook) ?? Tidbits()
        Group {
            switch subject {
            case .author:
                if let author = tidbits.author { TidbitAuthorPage(author: author, works: tidbits.works, audiobook: audiobook) }
            case .character(let id):
                if let character = tidbits.characters.first(where: { $0.id == id }) {
                    TidbitCharacterPage(character: character, audiobook: audiobook)
                }
            case .narrator(let name):
                TidbitNarratorPage(name: name, person: tidbits.narrator(named: name), audiobook: audiobook)
            }
        }
        .tintedSheet()
        .presentationDetents([.large])
    }
}

// MARK: - What the pages are made of

/// A name over what there is to say, and where it comes from under it.
private struct TidbitPage<Content: View>: View {
    let name: String
    var detail: String?
    var isCharacter = false
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(spacing: 0) {
            RowOrColumn(spacing: 14) {
                HStack(spacing: 14) {
                    SheetCloseButton().accessibilityIdentifier(AccessibilityIdentifiers.Tidbits.closeButton)
                    TidbitInitials(name: name, isCharacter: isCharacter, size: 54)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).scaledFont(21, weight: .bold).accessibilityAddTraits(.isHeader)
                    if let detail { Text(detail).scaledFont(14).foregroundStyle(Color.quietText) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // Under the button, in line with the text of the page.
                .padding(.leading, dynamicTypeSize.isAccessibilitySize ? 8 : 0)
            }
            .padding(.leading, 16)
            .padding(.trailing, 24)
            .padding(.top, 20)
            .padding(.bottom, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 44)
            }
        }
    }
}

struct TidbitHeading: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .scaledFont(17, weight: .semibold)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, 24)
            .padding(.bottom, 6)
    }
}

struct TidbitText: View {
    let lines: [Tidbits.Line]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(lines, id: \.self) { line in
                VStack(alignment: .leading, spacing: 0) {
                    Text(line.text)
                        .scaledFont(15.5)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundStyle(.primary.opacity(0.88))
                    // Those of the article share the credit at the end of the page. These each have their own.
                    if !line.isFromWikipedia { TidbitSourceLink(source: line.source, origin: line.origin) }
                }
            }
        }
    }
}

/// Whose words these are, as their licence asks.
struct TidbitCredit: View {
    let article: Tidbits.Article
    var lines: [Tidbits.Line] = []

    private var credit: String {
        let told = lines.filter(\.isFromWikipedia)
        let source = (told.first { $0.translator != nil } ?? told.first)?.origin ?? Tidbits.Source.article(article).name
        return String(
            format: NSLocalizedString("From %@, CC BY-SA 4.0", comment: "Tidbits: the source, as in \"Wikipedia\", and its licence"),
            source
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if lines.contains(where: \.isFromWikipedia) { Text(credit).scaledFont(13).foregroundStyle(Color.quietText) }
            if let url = article.url {
                Link(destination: url) {
                    Text(NSLocalizedString("Read the Full Article", comment: "Tidbits: open Wikipedia"))
                        .scaledFont(14.5, weight: .semibold)
                        .accentText()
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
            }
        }
        .padding(.top, 24)
    }
}

/// A year, a title, and what can be done with it.
struct TidbitWorkRow<Action: View>: View {
    var year: Int?
    let title: String
    var detail: String?
    @ViewBuilder let action: Action

    var body: some View {
        RowOrColumn(spacing: 16, columnSpacing: 2) {
            if let year {
                // Not a quantity: no separator in "1872".
                Text(verbatim: String(year))
                    .scaledFont(15)
                    .monospacedDigit()
                    .foregroundStyle(Color.quietText)
                    .frame(minWidth: 40, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).scaledFont(15.5, weight: .semibold)
                if let detail { Text(detail).scaledFont(14).foregroundStyle(Color.quietText) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            action
        }
        .padding(.vertical, 6)
        .frame(minHeight: 60)
        .overlay(alignment: .bottom) { RowHairline() }
    }
}

/// Plays an audiobook the listener has, and closes what is over the page.
struct TidbitListenButton: View {
    let entry: LibraryEntry
    @State private var isOpening = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button {
            withHapticFeedback(.medium) {}
            Task {
                isOpening = true
                defer { isOpening = false }
                // A server's joins the Library first, which says why itself when it cannot.
                guard let book = await entry.joined() else { return }
                GlobalAudioManager.shared.loadAudiobook(book)
                GlobalAudioManager.shared.startPlaybackAfterOpeningBook()
                dismiss()
            }
        } label: {
            Text(NSLocalizedString("Listen", comment: "Search: play the result"))
                .scaledFont(14, weight: .bold)
                .foregroundStyle(Color.onAccent)
                .padding(.horizontal, 15)
                .frame(minHeight: 36)
                .background(.tint, in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isOpening)
        .accessibilityLabel(String(
            format: NSLocalizedString("Listen to %@", comment: "Accessibility: play this audiobook"), entry.title
        ))
    }
}

/// Keeps a book the listener does not have, or lets it go.
struct TidbitWantButton: View {
    let work: Tidbits.Work
    let author: String?
    private let wanted = WantedBooks.shared

    private var book: WantedBook { WantedBook(title: work.title, author: author, source: .tidbits) }

    var body: some View {
        let kept = wanted.wanted(book.identity)
        Button {
            withHapticFeedback(.medium) { if let kept { wanted.remove(kept.id) } else { wanted.add(book) } }
        } label: {
            Text(kept == nil
                ? NSLocalizedString("Add", comment: "Tidbits: keep a book in Want to Read")
                : NSLocalizedString("In Want to Read", comment: "A book the listener does not have was kept"))
                .scaledFont(14, weight: .semibold)
                .foregroundStyle(kept == nil ? AnyShapeStyle(Color.chosenAccent) : AnyShapeStyle(Color.quietText))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(
            format: kept == nil
                ? NSLocalizedString("Add %@ to Want to Read", comment: "Accessibility: keep this book")
                : NSLocalizedString("Remove %@ from Want to Read", comment: "Accessibility: let go of this book"),
            work.title
        ))
    }
}

/// Books, each played when the listener has it, and otherwise kept for later.
struct TidbitWorks: View {
    let works: [Tidbits.Work]
    let owned: [LibraryEntry]
    /// Who wrote those that do not say.
    let author: String?

    var body: some View {
        ForEach(works) { work in
            TidbitWorkRow(year: work.year, title: work.title, detail: work.author) {
                if let entry = owned.first(where: work.isIn) {
                    TidbitListenButton(entry: entry)
                } else {
                    TidbitWantButton(work: work, author: work.author ?? author)
                }
            }
        }
    }
}

/// The page a list of books is on, when ChatGPT found it.
private struct TidbitListSource: View {
    let page: URL?

    var body: some View {
        if let page { TidbitSourceLink(source: .page(page), origin: Tidbits.Source.page(page).name) }
    }
}

extension Tidbits.Work {
    /// Whether that audiobook, of the same author, is this book.
    func isIn(_ entry: LibraryEntry) -> Bool { (names + [title]).contains { TidbitFinder.isSameTitle(entry.title, $0) } }
}

// MARK: - The author

private struct TidbitAuthorPage: View {
    let author: Tidbits.Person
    let works: [Tidbits.Work]
    let owned: [LibraryEntry]

    init(author: Tidbits.Person, works: [Tidbits.Work], audiobook: AudiobookModel) {
        self.author = author
        self.works = works
        owned = LibraryEntry.others(
            by: TidbitQuery.authors(in: audiobook.author ?? "").map { LibraryPerson(role: .author, name: $0) }, than: audiobook
        )
    }

    /// "French writer, 1828 – 1905". Of someone alive, only what they do.
    private var detail: String? {
        let years = author.born.flatMap { born in author.died.map { "\(born) – \($0)" } }
        let parts = [author.about, years].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    var body: some View {
        TidbitPage(name: author.name, detail: detail) {
            if !author.lines.isEmpty {
                // Wikipedia's are about the time of the book; ChatGPT's may be about anything.
                TidbitHeading(author.lines.allSatisfy(\.isFromWikipedia)
                    ? NSLocalizedString("While Writing It", comment: "Tidbits, on the author: what was going on then")
                    : NSLocalizedString("Who They Are", comment: "Tidbits, on the narrator"))
                TidbitText(lines: author.lines)
            }
            if !owned.isEmpty {
                TidbitHeading(NSLocalizedString("Already in Your Library", comment: "Tidbits: the author's audiobooks the listener has"))
                ForEach(owned) { entry in
                    TidbitWorkRow(year: works.first { $0.isIn(entry) }?.year, title: entry.title) { TidbitListenButton(entry: entry) }
                }
            }
            let missing = works.filter { work in !owned.contains(where: work.isIn) }
            if !missing.isEmpty {
                TidbitHeading(NSLocalizedString("Their Other Books", comment: "Tidbits: the author's books the listener does not have"))
                TidbitWorks(works: missing, owned: [], author: author.name)
                TidbitListSource(page: author.page)
            }
            if let article = author.article { TidbitCredit(article: article, lines: author.lines) }
        }
    }
}

// MARK: - Who reads it

private struct TidbitNarratorPage: View {
    let name: String
    let person: Tidbits.Person?
    let others: [LibraryEntry]

    init(name: String, person: Tidbits.Person?, audiobook: AudiobookModel) {
        self.name = name
        self.person = person
        others = LibraryEntry.others(by: [LibraryPerson(role: .narrator, name: name)], than: audiobook)
    }

    var body: some View {
        TidbitPage(name: name, detail: person?.about ?? NSLocalizedString("The narrator", comment: "About the Book: under a name")) {
            if !others.isEmpty {
                TidbitHeading(NSLocalizedString("Also Read by This Voice", comment: "Tidbits: the narrator's other audiobooks the listener has"))
                ForEach(others) { entry in
                    TidbitWorkRow(title: entry.title, detail: entry.author.isEmpty ? nil : entry.author) { TidbitListenButton(entry: entry) }
                }
            }
            if let person {
                let works = person.works.filter { work in !others.contains(where: work.isIn) }
                if !works.isEmpty {
                    TidbitHeading(NSLocalizedString(
                        "Their Other Audiobooks", comment: "Tidbits: what else the narrator reads, that the listener does not have"
                    ))
                    TidbitWorks(works: works, owned: [], author: nil)
                    TidbitListSource(page: person.page)
                }
                if !person.lines.isEmpty {
                    TidbitHeading(NSLocalizedString("Who They Are", comment: "Tidbits, on the narrator"))
                    TidbitText(lines: person.lines)
                }
                if let article = person.article { TidbitCredit(article: article, lines: person.lines) }
            }
        }
    }
}

// MARK: - Who is in it

private struct TidbitCharacterPage: View {
    let character: Tidbits.Character
    let audiobook: AudiobookModel
    @State private var isRevealed = false

    private var showsSecrets: Bool { audiobook.isFinished || isRevealed }

    var body: some View {
        TidbitPage(
            name: character.name,
            detail: character.creator.map {
                String(format: NSLocalizedString("A character by %@", comment: "Tidbits: who made the character up"), $0)
            } ?? NSLocalizedString("The character", comment: "About the Book: under a name"),
            isCharacter: true
        ) {
            if !character.nameLines.isEmpty {
                TidbitHeading(NSLocalizedString("Their Name", comment: "Tidbits: where a character's name comes from"))
                TidbitText(lines: character.nameLines)
            }
            if !character.roles.isEmpty {
                TidbitHeading(NSLocalizedString("On Screen", comment: "Tidbits: the films a character is in"))
                ForEach(character.roles) { role in roleRow(role) }
            }
            if character.hasSecrets {
                if showsSecrets { TidbitSecrets(character: character, audiobook: audiobook) } else { veil }
            }
            TidbitCredit(
                article: character.article, lines: character.nameLines + (showsSecrets ? character.past : [])
            )
        }
    }

    private func roleRow(_ role: Tidbits.Character.Role) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(verbatim: String(role.year))
                .scaledFont(15)
                .monospacedDigit()
                .foregroundStyle(Color.quietText)
                .frame(minWidth: 40, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text(role.label).scaledFont(15.5, weight: .semibold)
                if let actor = role.actor { Text(actor).scaledFont(14).foregroundStyle(Color.quietText) }
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    /// What would give the story away stays folded until the end of the book.
    private var veil: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(veiled, systemImage: "lock.fill").scaledFont(16, weight: .semibold)
            Text(NSLocalizedString(
                "It gives the story away. You will find it here at the end of the book.",
                comment: "Tidbits: over what is hidden until the audiobook is finished"
            ))
            .scaledFont(14.5)
            .foregroundStyle(Color.quietText)
            Button(NSLocalizedString("Show Anyway", comment: "Tidbits: reveal what gives the story away")) {
                withHapticFeedback { withAnimation(.easeOut(duration: 0.25)) { isRevealed = true } }
            }
            .buttonStyle(.text)
            .scaledFont(14.5, weight: .semibold)
            .accentText()
            .accessibilityIdentifier(AccessibilityIdentifiers.Tidbits.showAnywayButton)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.top, 18)
        .padding(.bottom, 6)
        .card(cornerRadius: 20)
        .padding(.top, 22)
    }

    private var veiled: String {
        switch (character.past.isEmpty, character.returns.isEmpty) {
        case (false, false): NSLocalizedString("Their Past and Their Other Novels", comment: "Tidbits: what is hidden about a character")
        case (false, true): NSLocalizedString("Their Past", comment: "Tidbits: heading, on a character")
        default: NSLocalizedString("Their Other Novels", comment: "Tidbits: heading, on a character")
        }
    }
}

extension Tidbits.Character.Role {
    /// "Nautilus, series"
    var label: String {
        switch kind {
        case .film: title
        case .series: String(format: NSLocalizedString("%@, series", comment: "Tidbits: a television series, by its title"), title)
        case .miniseries: String(format: NSLocalizedString("%@, miniseries", comment: "Tidbits: a short television series, by its title"), title)
        }
    }
}

/// What a listener only wants to read once they know the end.
struct TidbitSecrets: View {
    let character: Tidbits.Character
    let audiobook: AudiobookModel
    /// The page after the book speaks of several characters, and names each.
    var isNamed = false

    var body: some View {
        if !character.past.isEmpty {
            TidbitHeading(isNamed
                ? String(
                    format: NSLocalizedString("What you did not read about %@", comment: "Tidbits, after the end: a character's name"), character.name
                )
                : NSLocalizedString("Their Past", comment: "Tidbits: heading, on a character"))
            TidbitText(lines: character.past)
        }
        if !character.returns.isEmpty {
            TidbitHeading(isNamed
                ? String(
                    format: NSLocalizedString("Where to meet %@ again", comment: "Tidbits, after the end: a character's name"), character.name
                )
                : NSLocalizedString("Their Other Novels", comment: "Tidbits: heading, on a character"))
            TidbitWorks(
                works: character.returns,
                owned: LibraryEntry.others(
                    by: TidbitQuery.authors(in: audiobook.author ?? "").map { LibraryPerson(role: .author, name: $0) }, than: audiobook
                ),
                author: audiobook.author
            )
        }
    }
}
