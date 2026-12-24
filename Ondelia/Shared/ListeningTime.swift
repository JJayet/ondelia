import Foundation
import LibraryModels

extension AudiobookModel {
    /// The listening time left from the saved position, at the speed the audiobook plays at.
    @MainActor var timeLeft: TimeInterval {
        max(duration - currentPosition, 0) / Double(GlobalAudioManager.shared.storedSpeed(for: self))
    }

    /// Those the file names in one string: "Jeff Hays, Travis Baldree & Annie Ellicott".
    var narrators: [String] { Self.names(in: narrator ?? "") }

    static func names(in text: String) -> [String] {
        text.components(separatedBy: CharacterSet(charactersIn: ",;&/"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}
