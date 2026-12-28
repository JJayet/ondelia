import SwiftUI

/// Downloads, the scan for credits and imports in flight, one row each above the shelf, and what the scan
/// has to say once it is over.
///
/// A view of its own, so their progress redraws these rows and not the Library around them.
/// The list row modifiers do nothing outside a list, where the margin is padding instead.
struct LibraryActivityView: View {
    let manager: AudiobookManager
    let margin: CGFloat
    let isInList: Bool

    var body: some View {
        Group {
            if !AudiobookShelfService.shared.downloads.isEmpty { DownloadingIndicatorView() }
            if CreditsDetector.shared.progress != nil { DetectingCreditsIndicatorView() }
            if let missed = CreditsDetector.shared.missedAnswer { MissedCreditsAnswerView(missed: missed) }
            if manager.isImporting { ImportingIndicatorView(manager: manager) }
        }
        .padding(.horizontal, isInList ? 0 : margin)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 4, leading: margin, bottom: 4, trailing: margin))
    }
}
