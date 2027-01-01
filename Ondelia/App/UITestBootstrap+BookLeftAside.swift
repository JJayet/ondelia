#if DEBUG
import Foundation
import LibraryModels
import SwiftData
import UIKit

// MARK: - An audiobook left aside
//
// `--seed-left-aside`, on top of `--seed-showcase`: a well-known novel put down twelve days ago, with all
// that Ondelia keeps around an audiobook. No simulator has the models that write it, and nothing is asked
// of Wikipedia. The facts are true: these screens end up in the App Store.
extension UITestBootstrap {
    private static func text(_ french: String, _ english: String) -> String {
        ChapterNotes.language.hasPrefix("fr") ? french : english
    }

    private static let day: TimeInterval = 86_400
    /// Made up, like the page that speaks of her.
    private static let narrator = "Camille Rivage"
    private static let chapterLength: TimeInterval = 100
    /// Midway through its chapter 30.
    private static let position: TimeInterval = 2_950

    static func seedBookLeftAside(context: ModelContext) throws {
        for wanted in try context.fetch(FetchDescriptor<WantedBookModel>()) { context.delete(wanted) }
        for note in try context.fetch(FetchDescriptor<ChapterNoteModel>()) { context.delete(note) }

        let book = AudiobookModel(
            title: text("Vingt mille lieues sous les mers", "Twenty Thousand Leagues Under the Seas"),
            author: "Jules Verne",
            narrator: narrator,
            fileURL: AudiobookModel.storedPath(for: try showcaseAudio(named: "left-aside", seconds: 4_700)),
            duration: 47 * chapterLength,
            currentPosition: position,
            coverImageData: cover(
                title: text("Vingt mille lieues sous les mers", "Twenty Thousand Leagues"), author: "Jules Verne",
                colors: (#colorLiteral(red: 0.1, green: 0.42, blue: 0.5, alpha: 1), #colorLiteral(red: 0.02, green: 0.1, blue: 0.2, alpha: 1))
            ),
            dateAdded: Date(timeIntervalSinceNow: -40 * day),
            lastPlayed: Date(timeIntervalSinceNow: -12 * day)
        )
        for number in 1...47 {
            let chapter = ChapterModel(
                title: chapterTitles[number] ?? "\(text("Chapitre", "Chapter")) \(number)", chapterNumber: Int16(number),
                startTime: Double(number - 1) * chapterLength, endTime: Double(number) * chapterLength
            )
            chapter.audiobook = book
            context.insert(chapter)
        }
        context.insert(book)

        let sequel = AudiobookModel(
            title: text("Le Tour du monde en quatre-vingts jours", "Around the World in Eighty Days"),
            author: "Jules Verne",
            fileURL: AudiobookModel.storedPath(for: try showcaseAudio(named: "arrived", seconds: 3_600)),
            duration: 3_600,
            coverImageData: cover(
                title: text("Le Tour du monde en 80 jours", "Around the World in Eighty Days"), author: "Jules Verne",
                colors: (#colorLiteral(red: 0.82, green: 0.36, blue: 0.2, alpha: 1), #colorLiteral(red: 0.25, green: 0.08, blue: 0.1, alpha: 1))
            ),
            dateAdded: Date()
        )
        context.insert(sequel)

        if ProcessInfo.processInfo.arguments.contains("--without-notes") {
            hearQuickly()
        } else {
            try keepNotes(on: book, context: context)
        }
        keepWanted(arrived: sequel, context: context)
        BookTidbits.shared.show(tidbits, around: book)
        converse(about: sequel)
        try context.save()
    }

    // MARK: - "Previously…"

    private static var chapterTitles: [Int: String] {
        [
            25: text("L'océan Indien", "The Indian Ocean"),
            26: text("Une nouvelle proposition du capitaine Nemo", "A New Proposition from Captain Nemo"),
            27: text("Une perle de dix millions", "A Pearl Worth Ten Million"),
            28: text("La mer Rouge", "The Red Sea"),
            29: "Arabian Tunnel",
            30: text("L'Archipel grec", "The Greek Islands")
        ]
    }

    /// The audio is silent, and the simulator cannot write down what it hears.
    private static func hearQuickly() {
        ChapterNotes.shared.openEar = { _, _ in
            { range in
                try await Task.sleep(for: .seconds(1.5))
                let day = Int(range.lowerBound / 60)
                return text(
                    "Le jour \(day), le capitaine Nemo conduit le Nautilus vers le sud. Le professeur Aronnax note ce qu'il voit "
                        + "par la vitre du salon. Ned Land demande encore quand ils pourront quitter le bord. Conseil classe les "
                        + "poissons. Le soir, Nemo joue de l'orgue, seul, et personne n'ose entrer dans la pièce.",
                    "On day \(day), Captain Nemo takes the Nautilus south. Professor Aronnax writes down what he sees through the "
                        + "window. Ned Land asks again when they can leave the ship. Conseil sorts the fish. In the evening, Nemo "
                        + "plays the organ, alone, and nobody dares to come in."
                )
            }
        }
    }

    private static func keepNotes(on book: AudiobookModel, context: ModelContext) throws {
        let notes: [Int: String] = [
            // One that could not be written is said to be missing.
            25: "",
            26: text(
                "Nemo propose de visiter les pêcheries de perles de Ceylan. Aronnax accepte, un peu inquiet à l'idée des requins.",
                "Nemo offers to visit the pearl fisheries of Ceylon. Aronnax agrees, a little worried about the sharks."
            ),
            27: text(
                "Nemo montre une perle énorme, cachée dans une grotte. Il défend ensuite un pêcheur contre un requin, "
                    + "et Ned Land tue la bête.",
                "Nemo shows them an enormous pearl, hidden in a cave. He then defends a diver from a shark, and Ned Land kills it."
            ),
            28: text(
                "Le Nautilus entre dans la mer Rouge. Nemo révèle un passage sous l'isthme de Suez.",
                "The Nautilus enters the Red Sea. Nemo reveals a passage under the isthmus of Suez."
            ),
            29: text(
                "Ned Land harponne un dugong. Dans la nuit, Nemo prend lui-même la barre, et le Nautilus passe sous Suez.",
                "Ned Land harpoons a dugong. That night Nemo takes the helm himself, and the Nautilus goes under Suez."
            )
        ]
        for (number, note) in notes {
            context.insert(ChapterNoteModel(
                audiobookID: book.id, start: Double(number - 1) * chapterLength, end: Double(number) * chapterLength,
                text: note, language: ChapterNotes.language, writer: .device,
                writerVersion: DeviceRecapMind().version
            ))
        }

        let recap = Recap(
            sentences: [
                text(
                    "Le professeur Aronnax, Conseil et Ned Land sont toujours prisonniers du Nautilus.",
                    "Professor Aronnax, Conseil and Ned Land are still prisoners of the Nautilus."
                ),
                text(
                    "À Ceylan, le capitaine Nemo a défendu un pêcheur de perles contre un requin.",
                    "In Ceylon, Captain Nemo defended a pearl diver from a shark."
                ),
                text(
                    "En mer Rouge, il a livré un secret : un passage sous l'isthme de Suez.",
                    "In the Red Sea, he shared a secret: a passage under the isthmus of Suez."
                ),
                text(
                    "Il a pris lui-même la barre, et le Nautilus a gagné la Méditerranée en une nuit.",
                    "He took the helm himself, and the Nautilus reached the Mediterranean in a single night."
                ),
                text("Ned Land, lui, ne pense qu'à s'enfuir.", "As for Ned Land, all he thinks of is escape.")
            ],
            chapters: [26, 27, 28, 29, 29], position: position, language: ChapterNotes.language,
            writer: ChapterNoteModel.Writer.device.rawValue
        )
        let files = ChapterNotes.shared.files
        try FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
        try JSONEncoder().encode(recap).write(to: files.appending(path: "\(book.id.uuidString).json"))
        keepPlot(of: book, told: notes.filter { !$0.value.isEmpty }.sorted { $0.key < $1.key }.map { (number: $0.key, text: $0.value) })
    }

    /// Two questions still open, and one answered.
    private static func keepPlot(of book: AudiobookModel, told: [PlotLedger.Note]) {
        var ledger = PlotLedger(language: ChapterNotes.language)
        ledger.read(
            text(
                """
                Comment le Nautilus quittera-t-il la mer Rouge ? | 28 | Nemo révèle un passage sous l'isthme de Suez. | ?
                Comment le Nautilus quittera-t-il la mer Rouge ? | 29 | Nemo prend la barre, et le Nautilus passe sous Suez. | !
                Pourquoi Nemo a-t-il fui les hommes ? | 27 | Il défend pourtant un pêcheur contre un requin. | ?
                Ned Land parviendra-t-il à s'enfuir ? | 27 | Ned Land tue le requin, et reste prisonnier. | ?
                Ned Land parviendra-t-il à s'enfuir ? | 29 | Ned Land harponne un dugong, et ne pense qu'à partir. | ?
                """,
                """
                How will the Nautilus leave the Red Sea? | 28 | Nemo reveals a passage under the isthmus of Suez. | ?
                How will the Nautilus leave the Red Sea? | 29 | Nemo takes the helm, and the Nautilus goes under Suez. | !
                Why did Nemo turn away from mankind? | 27 | Yet he defends a diver from a shark. | ?
                Will Ned Land manage to escape? | 27 | Ned Land kills the shark, and is still a prisoner. | ?
                Will Ned Land manage to escape? | 29 | Ned Land harpoons a dugong, and thinks only of leaving. | ?
                """
            ),
            of: told, raw: told.map(\.text),
            known: RecapText.words(in: told.map(\.text).joined(separator: " ") + " " + (book.title ?? ""), from: 2)
        )
        ChapterNotes.shared.keep(ledger, as: .plot, of: book.id)
    }

    // MARK: - Want to Read

    private static func keepWanted(arrived audiobook: AudiobookModel, context: ModelContext) {
        let arrived = WantedBookModel(
            title: audiobook.title ?? "", author: audiobook.author, duration: audiobook.duration,
            reason: text("Un voyage à finir en un week-end.", "A journey to finish in a weekend."),
            source: .librarian, addedAt: Date(timeIntervalSinceNow: -9 * day)
        )
        arrived.arrivedBookID = audiobook.id
        arrived.arrivedAt = Date()
        arrived.isArrivalSure = true
        context.insert(arrived)
        context.insert(WantedBookModel(
            title: text("De la Terre à la Lune", "From the Earth to the Moon"), author: "Jules Verne",
            source: .tidbits, addedAt: Date(timeIntervalSinceNow: -2 * day)
        ))
        context.insert(WantedBookModel(
            title: "Frankenstein", author: "Mary Shelley", duration: 8.5 * 3_600,
            reason: text(
                "Vous aimez les savants qui vont trop loin.", "You like scientists who go too far."
            ),
            source: .librarian, addedAt: Date(timeIntervalSinceNow: -5 * day)
        ))
    }

    // MARK: - The Librarian

    private static func converse(about audiobook: AudiobookModel) {
        let taste = text("Aime les voyages", "Likes journeys")
        LibrarianTastes.shared.keep(taste)
        let book = ShelfBook(
            id: audiobook.id.uuidString, title: audiobook.title ?? "", author: audiobook.author, duration: audiobook.duration
        )
        LibrarianConversation.shared.show(
            [.init(
                message: text("Fatigué, mais envie de partir loin.", "Tired, but I'd like to go far away."),
                state: .answered(.init(
                    say: text(
                        "Alors rien de compliqué ce soir. Celui-ci se laisse écouter, et il fait le tour du monde.",
                        "Nothing complicated tonight, then. This one is easy to follow, and it goes around the world."
                    ),
                    offer: .init(
                        book: .owned(book),
                        why: text(
                            "Des chapitres courts, un pari, et l'auteur que vous écoutez déjà.",
                            "Short chapters, a wager, and the author you are already listening to."
                        )
                    ),
                    taste: taste
                ))
            )],
            replies: [text("Plus court", "Something shorter"), text("Un autre auteur", "Another author")]
        )
    }

    // MARK: - "About the Book"

    private static var tidbits: Tidbits {
        let language = text("fr", "en")
        func line(_ french: String, _ english: String, _ article: String) -> Tidbits.Line {
            .init(text: text(french, english), source: .article(.init(language: language, title: article)))
        }
        func work(_ id: String, _ french: String, _ english: String, _ year: Int) -> Tidbits.Work {
            .init(id: id, title: text(french, english), year: year, names: [french, english])
        }
        let page = URL(string: "https://example.org/voices")
        func found(_ french: String, _ english: String) -> Tidbits.Line {
            .init(text: text(french, english), source: .page(page ?? URL(filePath: "/")))
        }
        let novel = text("Vingt Mille Lieues sous les mers", "Twenty Thousand Leagues Under the Seas")
        let nemo = text("Capitaine Nemo", "Captain Nemo")
        let island = work("island", "L'Île mystérieuse", "The Mysterious Island", 1875)
        return Tidbits(
            lines: [
                line(
                    "« Vingt mille lieues », c'est la distance parcourue, pas la profondeur : environ 80\u{202F}000 km.",
                    "“Twenty thousand leagues” is the distance travelled, not the depth: about 80,000 km.", novel
                ),
                line(
                    "Le Nautilus reprend le nom du sous-marin de Robert Fulton, mis au point en 1797.",
                    "The Nautilus takes its name from the submarine Robert Fulton designed in 1797.", novel
                )
            ],
            author: .init(
                id: "verne", name: "Jules Verne", about: text("Écrivain français", "French writer"), born: 1828, died: 1905,
                article: .init(language: language, title: "Jules Verne"),
                lines: [line(
                    "De 1867 à 1869, Verne et son éditeur, Hetzel, débattent par lettres du passé à donner au capitaine.",
                    "From 1867 to 1869, Verne and his publisher, Hetzel, argued by letter over the captain's past.", "Jules Verne"
                )]
            ),
            works: [
                work("center", "Voyage au centre de la Terre", "Journey to the Center of the Earth", 1864),
                work("moon", "De la Terre à la Lune", "From the Earth to the Moon", 1865),
                work("eighty", "Le Tour du monde en quatre-vingts jours", "Around the World in Eighty Days", 1872),
                island
            ],
            characters: [.init(
                id: "nemo", name: nemo, creator: "Jules Verne", article: .init(language: language, title: nemo),
                roles: [
                    .init(id: "1", title: text("Vingt mille lieues sous les mers", "20,000 Leagues Under the Sea"), year: 1954,
                          actor: "James Mason"),
                    .init(id: "2", title: text("La Ligue des gentlemen extraordinaires", "The League of Extraordinary Gentlemen"),
                          year: 2003, actor: "Naseeruddin Shah"),
                    .init(id: "3", title: "Nautilus", year: 2024, kind: .series, actor: "Shazad Latif")
                ],
                onScreenSince: 1916,
                nameLines: [line(
                    "« Nemo » veut dire « personne » en latin.", "“Nemo” means “no one” in Latin.", nemo
                )],
                past: [line(
                    "Verne voulait en faire un aristocrate polonais. Son éditeur, Hetzel, s'y est opposé.",
                    "Verne wanted him to be a Polish nobleman. His publisher, Hetzel, was against it.", nemo
                )],
                returns: [island]
            )],
            narrators: [.init(
                id: "narrator", name: narrator, about: text("Comédienne", "Actress"),
                lines: [found(
                    "Elle a enregistré tout le roman debout, pour garder le souffle des tempêtes.",
                    "She recorded the whole novel standing up, to keep the breath of its storms."
                )],
                works: [
                    .init(id: "dick", title: "Moby Dick", author: "Herman Melville"),
                    .init(id: "treasure", title: text("L'Île au trésor", "Treasure Island"), author: "Robert Louis Stevenson"),
                    .init(id: "waves", title: text("Les Vagues", "The Waves"), author: "Virginia Woolf")
                ],
                page: page
            )],
            isWritten: true, isSearched: true
        )
    }
}
#endif
