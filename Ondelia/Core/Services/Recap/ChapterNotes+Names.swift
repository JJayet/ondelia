import Foundation
import LibraryModels
import SwiftData

// MARK: - Names the transcript misheard
extension ChapterNotes {
    func fixes(for audiobookID: UUID) -> [NameFix] {
        once(\.fixes, for: audiobookID) {
            let records = try? context?.fetch(FetchDescriptor<NameFixModel>(
                predicate: #Predicate { $0.audiobookID == audiobookID }, sortBy: [SortDescriptor(\.fixedAt)]
            ))
            return (records ?? []).map { NameFix(heard: $0.heard, written: $0.written) }
        }
    }

    /// Puts `heard` right in every note of the audiobook, those to come included.
    func fix(_ heard: String, as written: String, in audiobookID: UUID) {
        let heard = heard.trimmingCharacters(in: .whitespaces)
        let written = written.trimmingCharacters(in: .whitespaces)
        guard !heard.isEmpty, !written.isEmpty, heard != written, let context else { return }
        context.insert(NameFixModel(audiobookID: audiobookID, heard: heard, written: written))
        store.save()
        let fix = [NameFix(heard: heard, written: written)]
        ready[audiobookID] = ready[audiobookID]?.fixed(by: fix)
        stories[audiobookID] = stories[audiobookID]?.fixed(by: fix)
        people[audiobookID] = people[audiobookID]?.map { $0.fixed(by: fix) }
        reload()
    }
}
