import LibraryModels
import SwiftUI

/// The shelf as a table, on iPad and Mac: a heading, then a line per audiobook under it. The lines
/// are rows of the Library's list, so what is over the shelf scrolls with them.
///
/// The columns: cover, title, author, progress, length.
struct LibraryTableLine<Cover: View, Marks: View>: View {
    let title: String
    let author: String
    /// 0…1, nil for a server audiobook, never listened to.
    let progress: Double?
    var isFinished = false
    let duration: TimeInterval
    /// Every other line sits on a band of its own.
    let isBanded: Bool
    @ViewBuilder let cover: Cover
    /// Beside the title: linked, on the server, credits found.
    @ViewBuilder let marks: Marks

    var body: some View {
        LibraryTableColumns {
            cover
            HStack(spacing: 6) {
                Text(title).scaledFont(14, weight: .semibold).lineLimit(1)
                marks
            }
            Text(author.isEmpty ? "–" : author)
                .scaledFont(14)
                .foregroundStyle(Color.quietText)
                .lineLimit(1)
            progressCell
            Text(duration.hoursMinutesFormatted)
                .scaledFont(13.5)
                .monospacedDigit()
                .foregroundStyle(Color.quietText)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 48)
        .background(isBanded ? Color.primary.opacity(0.045) : .clear, in: .rect(cornerRadius: 10))
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var progressCell: some View {
        if let progress, progress > 0, !isFinished {
            ProgressLine(value: progress)
                .accessibilityElement()
                .accessibilityLabel(String(
                    format: NSLocalizedString("%d%% listened", comment: "Percent of the book heard"), Int(progress * 100)
                ))
        } else {
            Text(isFinished
                ? NSLocalizedString("Completed", comment: "Filter: completed books")
                : NSLocalizedString("Not Started", comment: "Filter: books not started"))
                .scaledFont(13)
                .foregroundStyle(Color.quietText)
                .lineLimit(1)
        }
    }
}

/// The names of the columns. A tap on one the shelf can be sorted by does so.
struct LibraryTableHeading: View {
    @Binding var sort: LibraryView.SortOption

    var body: some View {
        LibraryTableColumns {
            Color.clear.frame(height: 1).accessibilityHidden(true)
            column(.title)
            column(.author)
            column(.progress)
            Text(NSLocalizedString("Duration", comment: "Table column: duration"))
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .scaledFont(12.5, weight: .semibold)
        .foregroundStyle(Color.quietText)
        .lineLimit(1)
        .padding(.horizontal, 10)
        .frame(minHeight: 32)
    }

    private func column(_ option: LibraryView.SortOption) -> some View {
        Button {
            withHapticFeedback { sort = option }
        } label: {
            HStack(spacing: 4) {
                Text(option.displayName)
                if sort == option {
                    Image(systemName: "chevron.down").scaledSymbol(9, weight: .bold).accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(sort == option ? .isSelected : [])
    }
}

/// Five cells in a row: the cover and the length keep their width, the others share what is left.
/// A `Layout` rather than a `Grid`, whose columns do not line up from one row of a list to the next.
private struct LibraryTableColumns: Layout {
    private static let spacing: CGFloat = 14
    private static let shares: [CGFloat] = [2.2, 1.5, 1]

    private func widths(in total: CGFloat) -> [CGFloat] {
        let cover: CGFloat = 44, length: CGFloat = 110
        let free = max(total - cover - length - Self.spacing * 4, 0)
        let whole = Self.shares.reduce(0, +)
        return [cover] + Self.shares.map { free * $0 / whole } + [length]
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let total = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 700, height: 48)).width
        let heights = zip(subviews, widths(in: total)).map { subview, width in
            subview.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        }
        return CGSize(width: total, height: heights.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (subview, width) in zip(subviews, widths(in: bounds.width)) {
            subview.place(
                at: CGPoint(x: x, y: bounds.midY), anchor: .leading,
                proposal: ProposedViewSize(width: width, height: nil)
            )
            x += width + Self.spacing
        }
    }
}
