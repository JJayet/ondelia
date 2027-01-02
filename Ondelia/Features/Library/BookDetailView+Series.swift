import LibraryModels
import SwiftUI

// MARK: - Series picker
extension BookDetailView {
    /// One request, then the dialog — only when there is something to choose from.
    func openSeriesPicker() async {
        guard let options = await HardcoverService.shared.seriesOptions(for: audiobook) else {
            seriesProblem = NSLocalizedString(
                "Hardcover did not answer. Try again in a moment.", comment: "Collection page: the series could not be changed"
            )
            return
        }
        guard !options.isEmpty else {
            seriesProblem = NSLocalizedString(
                "Hardcover lists no series for this audiobook.", comment: "Book page: there is no series to choose from"
            )
            return
        }
        seriesOptions = options
        withHapticFeedback { showingSeriesPicker = true }
    }

    @ViewBuilder
    var seriesPickerButtons: some View {
        ForEach(seriesOptions) { series in
            Button {
                Task { await HardcoverService.shared.setSeries(series, for: audiobook) }
            } label: {
                let badge = HardcoverLink(id: 0, title: "", author: "", seriesPosition: series.position).volumeBadge
                let title = [series.name, badge].compactMap { $0 }.joined(separator: " ")
                Text(series.id == audiobook.hardcover?.seriesID ? "✓ \(title)" : title)
            }
        }
    }
}
