import LibraryModels
import SwiftUI

// MARK: - Its series, and Up Next
extension CollectionDetailContent {
    /// "7 main books · 43h 24m left". Where Hardcover lists the books in several series, a tap on it says
    /// which one to follow.
    @ViewBuilder
    var seriesLine: some View {
        let line = Text(catalogueReads >= 0 ? group.headline : "").scaledFont(14.5).foregroundStyle(Color.quietText)
        if seriesOptions.count > 1, !isChoosingSeries {
            Button {
                withHapticFeedback { withAnimation(.snappy) { isChoosingSeries = true } }
            } label: {
                HStack(spacing: 7) {
                    line
                    Image(systemName: "chevron.down").scaledSymbol(11, weight: .bold).foregroundStyle(.tint).accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(.vertical, -10)
            .accessibilityHint(NSLocalizedString("Changes the series this collection follows", comment: "Collection page: hint of its count"))
            .accessibilityIdentifier(AccessibilityIdentifiers.Library.seriesLine)
        } else {
            line
        }
    }

    @ViewBuilder
    var seriesChoice: some View {
        if isChoosingSeries {
            SeriesChoiceCard(
                options: seriesOptions,
                current: group.seriesID.flatMap { SeriesCatalog.isChosen($0) ? $0 : nil }
            ) { series in
                guard await HardcoverService.shared.follow(series, in: collection) else { return false }
                // Long enough to see the check land.
                try? await Task.sleep(for: .milliseconds(260))
                withAnimation(.snappy) { isChoosingSeries = false }
                return true
            }
            .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
        }
    }

    /// Asks once which series to follow, when Hardcover lists the books in several.
    func readSeries() async {
        guard group.serverSeries == nil, let seriesID = group.seriesID,
              let book = group.books.first(where: { $0.hardcover?.seriesID == seriesID }),
              let link = book.hardcover else { return }
        let known = SeriesCatalog.options(forBook: link.id)
        show(known ?? [], for: seriesID)
        await PageFlights.shared.landed()
        let service = HardcoverService.shared
        let volumes = SeriesCatalog.volumes(for: seriesID)
        await service.refreshCatalog(seriesID: seriesID)
        if SeriesCatalog.volumes(for: seriesID) != volumes { catalogueReads += 1 }
        if known == nil { show(await service.seriesOptions(for: book) ?? [], for: seriesID) }
    }

    private func show(_ options: [HardcoverAPI.SeriesRef], for seriesID: Int) {
        guard options.count > 1 else { return }
        // At once on a page that is still coming in: its covers are on their way to the rows below.
        withAnimation(PageFlights.shared.isArriving ? nil : .snappy) {
            seriesOptions = options
            if !SeriesCatalog.isChosen(seriesID) { isChoosingSeries = true }
        }
    }

    /// Puts what is left of it in Up Next, after the audiobook in the player, and takes it back out.
    @ViewBuilder
    var upNextRows: some View {
        let isInUpNext = group.isInUpNext
        let count = group.toHear.count
        if count > 0 {
            Button {
                withHapticFeedback { withAnimation { isInUpNext ? group.removeFromUpNext() : group.addToUpNext(next: true) } }
            } label: {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(NSLocalizedString("Listen in a Row", comment: "Collection page: put its remaining books in Up Next"))
                            .scaledFont(16, weight: .semibold)
                        Text(Self.upNextLine(count, isIn: isInUpNext))
                            .scaledFont(13.5)
                            .foregroundStyle(Color.quietText)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: isInUpNext ? "checkmark" : "plus")
                        .scaledSymbol(17, weight: .semibold)
                        .foregroundStyle(isInUpNext ? AnyShapeStyle(Color.okGreen) : AnyShapeStyle(.tint))
                        .contentTransition(.symbolEffect(.replace))
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 62)
                .overlay(alignment: .bottom) { RowHairline() }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isInUpNext ? .isSelected : [])
            .accessibilityIdentifier(AccessibilityIdentifiers.Library.listenAfterRow)
        }
    }

    private static func upNextLine(_ count: Int, isIn: Bool) -> String {
        switch (isIn, count) {
        case (true, 1): NSLocalizedString("The book is in “Up Next”", comment: "Collection page: its one remaining book is queued")
        case (true, _): String(format: NSLocalizedString("The %d remaining books are in “Up Next”", comment: "Collection page: they are queued"), count)
        case (false, 1): NSLocalizedString("Put the book in “Up Next”", comment: "Collection page: queue its one remaining book")
        case (false, _): String(format: NSLocalizedString("Put the %d remaining books in “Up Next”", comment: "Collection page: queue them"), count)
        }
    }
}
