import SwiftUI

/// Downloads, the scan for credits and imports in flight, one row each above the shelf.
///
/// A view of its own, so their progress redraws these rows and not the Library around them.
/// The list row modifiers do nothing outside a list, where `padding` spaces the rows instead.
struct LibraryActivityView: View {
    let manager: AudiobookManager
    var padding: CGFloat?

    var body: some View {
        Group {
            if !AudiobookShelfService.shared.downloads.isEmpty { DownloadingIndicatorView() }
            if CreditsDetector.shared.progress != nil { DetectingCreditsIndicatorView() }
            if manager.isImporting { ImportingIndicatorView(manager: manager) }
        }
        .padding(.horizontal, padding ?? 0)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
    }
}
