import Foundation
import LibraryModels

extension ChapterModel {
    /// The chapter's own title, or "Chapter 12" in the listener's language.
    var displayTitle: String { Self.displayTitle(title, number: Int(chapterNumber)) }

    /// The title, when it says more than the chapter's number.
    var ownTitle: String? { Self.ownTitle(title, number: Int(chapterNumber)) }

    static func displayTitle(_ title: String?, number: Int) -> String {
        ownTitle(title, number: number) ?? String(
            format: NSLocalizedString("Chapter %d", comment: "Default chapter title with number"), number
        )
    }

    /// Libraries hold the English "Chapter 12" for chapters whose files had no title.
    private static func ownTitle(_ title: String?, number: Int) -> String? {
        guard let title, !title.isEmpty, title != "Chapter \(number)" else { return nil }
        return title
    }
}
