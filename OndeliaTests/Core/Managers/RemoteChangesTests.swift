import CoreData
import Foundation
import LibraryModels
import SwiftData
import Testing
@testable import Isora

/// Somebody else's rows, saved in this process: TipKit keeps its own so.
@Model
final class ForeignRecord {
    var name = ""
    init(name: String) { self.name = name }
}

@MainActor
struct RemoteChangesTests {
    /// What `isFromElsewhere` says of the save made by `insert`.
    private func isFromElsewhere(
        _ models: [any PersistentModel.Type], author: String?, insert: (ModelContext) -> Void
    ) throws -> [Bool] {
        let context = ModelContext(try ModelContainer(
            for: Schema(models), configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        ))
        context.autosaveEnabled = false
        context.author = author
        insert(context)
        let thread = ObjectIdentifier(Thread.current)
        nonisolated(unsafe) var answers: [Bool] = []
        let observer = NotificationCenter.default.addObserver(
            forName: .NSManagedObjectContextDidSave, object: nil, queue: nil
        ) { notification in
            // Other tests save too, on their own threads.
            guard ObjectIdentifier(Thread.current) == thread else { return }
            answers.append(AudiobookManager.isFromElsewhere(notification))
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        try context.save()
        return answers
    }

    @Test("Only the library's rows, saved by someone else, read the library again")
    func onlyTheLibrary() throws {
        let book: (ModelContext) -> Void = { $0.insert(AudiobookModel(title: "Emma")) }
        #expect(try isFromElsewhere(IsoraCurrentSchema.models, author: nil, insert: book) == [true])
        #expect(try isFromElsewhere(IsoraCurrentSchema.models, author: StoreAuthor.app, insert: book) == [false])
        #expect(try isFromElsewhere([ForeignRecord.self], author: nil) { $0.insert(ForeignRecord(name: "tip")) } == [false])
    }
}
