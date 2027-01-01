import LibraryModels
import SwiftUI

/// What the player opens the summary on.
enum RecapEntry: String, Identifiable, CaseIterable {
    case lately, story, plot, people, question

    var id: Self { self }

    @MainActor
    var name: String {
        switch self {
        case .lately: NSLocalizedString("I Lost Track", comment: "Player and Siri: sums up the last five minutes")
        case .story: NSLocalizedString("The Story", comment: "The story so far: tab")
        case .plot: NSLocalizedString("Plotlines", comment: "The story so far: tab")
        case .people: NSLocalizedString("Characters", comment: "The story so far: tab")
        case .question: NSLocalizedString("Ask a Question", comment: "Player: a question about the story so far")
        }
    }

    var symbol: String {
        switch self {
        case .lately: "text.quote"
        case .story: "clock.arrow.circlepath"
        case .plot: "point.topleft.down.to.point.bottomright.curvepath"
        case .people: "person.2"
        case .question: "questionmark.bubble"
        }
    }
}

/// The summary, opened over the player on one of its pages.
struct RecapVisit: Identifiable {
    let entry: RecapEntry
    /// The chapter whose note to show.
    var chapter: Int?

    var id: RecapEntry { entry }
}

/// In the corner of the player: the last five minutes for whoever lost track, then the summary and what it holds.
/// Used with `.equatable()`: see `PlayerMenuStyle`.
struct RecapMenu: View, Equatable {
    let onOpen: (RecapEntry) -> Void
    private let audiobookID: UUID
    private let isOffered: Bool
    @AppStorage(RecapPlan.daysKey) private var days = RecapPlan.defaultDays

    init(audiobook: AudiobookModel, onOpen: @escaping (RecapEntry) -> Void) {
        (self.onOpen, audiobookID, isOffered) = (onOpen, audiobook.id, ChapterNotes.shared.canTell(about: audiobook))
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.audiobookID == rhs.audiobookID && lhs.isOffered == rhs.isOffered
    }

    var body: some View {
        if isOffered, days > 0 {
            Menu { RecapMenuItems(onOpen: onOpen) } label: {
                Image(systemName: RecapEntry.story.symbol)
                    .font(.system(size: 19, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .playerMenu(.bare)
            .accessibilityLabel(NSLocalizedString("Summary", comment: "Player: accessibility label of the menu of the story so far"))
            .accessibilityIdentifier(AccessibilityIdentifiers.Player.recapButton)
        }
    }
}

struct RecapMenuItems: View {
    let onOpen: (RecapEntry) -> Void

    var body: some View {
        ForEach(RecapEntry.allCases) { entry in
            Button {
                withHapticFeedback { onOpen(entry) }
            } label: {
                Text(entry.name)
                if entry == .lately { Text(NSLocalizedString("Last 5 Minutes", comment: "The story so far: what was just heard")) }
                Image(systemName: entry.symbol)
            }
            .accessibilityIdentifier(AccessibilityIdentifiers.Player.recapEntry(entry.rawValue))
            // The one that is wanted at once stands apart.
            if entry == .lately || entry == .people { Divider() }
        }
    }
}
