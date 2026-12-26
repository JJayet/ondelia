import LibraryModels
import SwiftUI

/// "About the Book", on an audiobook's page: one true thing at a time, then who wrote it, who is in it and
/// who reads it. Nothing at all when there is nothing to tell.
struct AboutTheBookSection: View {
    let audiobook: AudiobookModel
    /// iPad and Mac have room for the people side by side.
    var isWide = false

    /// Someone who reads the audiobook, and something to say of them.
    struct Narrator: Identifiable {
        let name: String
        let others: [LibraryEntry]
        var id: String { name }
    }

    @State private var shown = 0
    @State private var sheet: TidbitSheet.Subject?
    @State private var showsEnding = false
    /// Read once: they go through the whole Library.
    @State private var narrators: [Narrator] = []
    private let store = BookTidbits.shared

    static var title: String { NSLocalizedString("About the Book", comment: "Tidbits from Wikipedia, on the audiobook's page") }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch store.isOn {
            case nil: if TidbitQuery(audiobook) != nil { invitation }
            case true?: if let tidbits = store.tidbits(around: audiobook) { content(tidbits) }
            case false?: EmptyView()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Again when its title, its author or its narrators change: it is another book to look up.
        .task(id: store.isOn == true ? TidbitQuery(audiobook) : nil) {
            guard store.isOn == true else { return }
            narrators = readers()
            store.look(around: audiobook)
        }
        .sheet(item: $sheet) { TidbitSheet(subject: $0, audiobook: audiobook) }
        .navigationDestination(isPresented: $showsEnding) { AfterTheBookView(audiobook: audiobook) }
    }

    private var heading: some View {
        Text(Self.title)
            .scaledFont(20, weight: .bold)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, 20)
    }

    // MARK: - The first time

    @ViewBuilder
    private var invitation: some View {
        heading
        Text(ChatGPTAccount.shared.answers(for: .librarian)
            ? NSLocalizedString(
                "Tidbits about the book, its author, its characters and its narrator. To find them, Ondelia sends the title, the author and the narrator to Wikipedia and to your ChatGPT, never your progress or your bookmarks.",
                comment: "About the Book: asked once, before anything is sent, when ChatGPT is connected"
            )
            : NSLocalizedString(
                "Tidbits about the book, its author, its characters and its narrator. To find them, Ondelia sends the title, the author and the narrator to Wikipedia, never your progress or your bookmarks.",
                comment: "About the Book: asked once, before anything is sent"
            ))
        .scaledFont(15.5)
        .foregroundStyle(.secondary)
        .padding(.top, 8)
        .padding(.bottom, 14)
        HStack(spacing: 10) {
            Button(NSLocalizedString("Turn On", comment: "About the Book: yes, look things up")) {
                withHapticFeedback(.medium) { withAnimation { store.setOn(true) } }
            }
            .buttonStyle(.capsule(height: 46))
            .accessibilityIdentifier(AccessibilityIdentifiers.Tidbits.turnOnButton)
            Button(NSLocalizedString("No Thanks", comment: "About the Book: no, do not look things up")) {
                withHapticFeedback { withAnimation { store.setOn(false) } }
            }
            .buttonStyle(.capsule(.quiet, height: 46))
            .accessibilityIdentifier(AccessibilityIdentifiers.Tidbits.noThanksButton)
        }
        .fixedSize(horizontal: true, vertical: false)
        .padding(.bottom, 20)
    }

    // MARK: - What there is

    @ViewBuilder
    private func content(_ tidbits: Tidbits) -> some View {
        let people = people(tidbits)
        if !tidbits.lines.isEmpty || !people.isEmpty {
            heading
            if !tidbits.lines.isEmpty { line(tidbits.lines) }
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 24), count: isWide && people.count > 1 ? 2 : 1), spacing: 0
            ) {
                ForEach(people) { person in
                    TidbitPersonRow(person: person) { sheet = person.subject }
                }
            }
            if audiobook.isFinished, tidbits.characters.contains(where: \.hasSecrets) {
                BookPageRow(title: AfterTheBookView.title) { showsEnding = true }
                    .accessibilityIdentifier(AccessibilityIdentifiers.Tidbits.endingRow)
            }
            Color.clear.frame(height: 16)
        }
    }

    @ViewBuilder
    private func line(_ lines: [Tidbits.Line]) -> some View {
        let index = shown % lines.count
        let line = lines[index]
        Text(line.text)
            .scaledFont(isWide ? 17 : 18.5, weight: .medium)
            .lineSpacing(4)
            .fixedSize(horizontal: false, vertical: true)
            .id(index)
            .transition(.opacity)
            .padding(.top, 8)
        HStack(spacing: 12) {
            TidbitSourceLink(source: line.source, origin: line.origin)
            Spacer(minLength: 0)
            if lines.count > 1 {
                Button(NSLocalizedString("Another", comment: "About the Book: show the next tidbit")) {
                    withHapticFeedback { withAnimation(.easeOut(duration: 0.25)) { shown = index + 1 } }
                }
                .buttonStyle(.plain)
                .scaledFont(14.5, weight: .semibold)
                .accentText()
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .accessibilityIdentifier(AccessibilityIdentifiers.Tidbits.anotherButton)
            }
        }
        .frame(minHeight: 44)
    }

    // MARK: - Who there is

    private func people(_ tidbits: Tidbits) -> [TidbitPersonRow.Person] {
        var people: [TidbitPersonRow.Person] = []
        if let author = tidbits.author {
            people.append(.init(
                subject: .author, name: author.name,
                detail: tidbits.works.isEmpty
                    ? NSLocalizedString("The author", comment: "About the Book: under a name")
                    : NSLocalizedString("The author, and their other books", comment: "About the Book: under a name")
            ))
        }
        for character in tidbits.characters {
            people.append(.init(
                subject: .character(character.id), name: character.name,
                detail: character.onScreenSince.map {
                    // Not a quantity: no separator in "1916".
                    String(
                        format: NSLocalizedString(
                            "The character, on screen since %@", comment: "About the Book: under a name; the argument is a year"
                        ),
                        String($0)
                    )
                } ?? NSLocalizedString("The character", comment: "About the Book: under a name"),
                isCharacter: true
            ))
        }
        for narrator in narrators {
            let person = tidbits.narrator(named: narrator.name)
            let hasOthers = !narrator.others.isEmpty || person?.works.isEmpty == false
            guard hasOthers || person?.article != nil || person?.lines.isEmpty == false else { continue }
            people.append(.init(
                subject: .narrator(narrator.name), name: narrator.name,
                detail: !hasOthers
                    ? NSLocalizedString("The narrator", comment: "About the Book: under a name")
                    : NSLocalizedString("The narrator, and their other audiobooks", comment: "About the Book: under a name")
            ))
        }
        return people
    }

    /// The first two, for a full cast would push the rest away. An author who reads their own book is
    /// there already.
    private func readers() -> [Narrator] {
        let authors = TidbitQuery.authors(in: audiobook.author ?? "")
        return audiobook.narrators
            .filter { name in !authors.contains { TidbitFinder.isSame($0, name) } }
            .prefix(2)
            .map { Narrator(name: $0, others: LibraryEntry.others(by: [LibraryPerson(role: .narrator, name: $0)], than: audiobook)) }
    }
}

extension Tidbits {
    /// What was found of someone the audiobook's file names.
    func narrator(named name: String) -> Person? { narrators.first { TidbitFinder.isSame($0.name, name) } }
}

/// Someone in "About the Book", and a way to know more.
struct TidbitPersonRow: View {
    struct Person: Identifiable {
        let subject: TidbitSheet.Subject
        let name: String
        let detail: String
        var isCharacter = false
        var id: String { subject.id }
    }

    let person: Person
    let action: () -> Void

    var body: some View {
        Button {
            withHapticFeedback { action() }
        } label: {
            HStack(spacing: 13) {
                TidbitInitials(name: person.name, isCharacter: person.isCharacter, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(person.name).scaledFont(16, weight: .semibold)
                    Text(person.detail).scaledFont(13.5).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                RowChevron()
            }
            .frame(minHeight: 66)
            .overlay(alignment: .bottom) { RowHairline() }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityIdentifiers.Tidbits.personRow(person.id))
    }
}

/// Initials in a circle: there is no picture to show without asking for one more thing.
struct TidbitInitials: View {
    let name: String
    /// "Captain Nemo" is an N: the title before the name says nothing.
    var isCharacter = false
    let size: CGFloat

    private var letters: String {
        let words = name.split(separator: " ")
        let shown = isCharacter ? words.suffix(1) : words.prefix(1) + words.dropFirst().suffix(1)
        return shown.compactMap(\.first).map { String($0).uppercased() }.joined()
    }

    var body: some View {
        Text(letters)
            .font(.system(size: size * 0.36, weight: .semibold))
            .frame(width: size, height: size)
            .background(.primary.opacity(0.14), in: Circle())
            .overlay { Circle().strokeBorder(.primary.opacity(0.2), lineWidth: 0.5) }
            .accessibilityHidden(true)
    }
}

/// "Wikipedia", or the name of a site, which opens the page the line comes from.
struct TidbitSourceLink: View {
    let source: Tidbits.Source
    let origin: String

    var body: some View {
        if let url = source.url {
            Link(destination: url) {
                Text(origin)
                    .scaledFont(13)
                    // `.secondary` alone would be a paler accent, in a link.
                    .foregroundStyle(Color.secondary)
                    .multilineTextAlignment(.leading)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityHint(NSLocalizedString("Opens the page it comes from", comment: "Accessibility hint: a link to Wikipedia or another site"))
        }
    }
}

extension Tidbits.Source {
    /// "Wikipedia", or "audible.com, found by ChatGPT"
    var name: String {
        switch self {
        case .article: NSLocalizedString("Wikipedia", comment: "Where a tidbit comes from")
        case .page(let url):
            String(
                format: NSLocalizedString("%@, found by ChatGPT", comment: "Where a tidbit comes from: a site, as in \"audible.com\""),
                url.host()?.replacing(/^www\./, with: "") ?? ""
            )
        }
    }
}

extension Tidbits.Line {
    /// "Wikipedia in English, translated on this device"
    var origin: String {
        guard isFromWikipedia else { return source.name }
        return switch translator {
        case nil: source.name
        case .device: NSLocalizedString("Wikipedia in English, translated on this device", comment: "Where a tidbit comes from")
        case .chatGPT: NSLocalizedString("Wikipedia in English, translated by ChatGPT", comment: "Where a tidbit comes from")
        }
    }
}
