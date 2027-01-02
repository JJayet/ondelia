import SwiftUI

/// "Which series are you following?": Hardcover can list one book in a series, a part of it, and the
/// universe around it, each with its own order.
struct SeriesChoiceCard: View {
    let options: [HardcoverAPI.SeriesRef]
    /// The one chosen before, if any.
    let current: Int?
    /// False when it could not be done.
    let onPick: (HardcoverAPI.SeriesRef) async -> Bool
    @State private var picked: Int?
    @State private var hasFailed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(NSLocalizedString("Which series are you following?", comment: "Collection page: Hardcover lists its books in several"))
                .scaledFont(16, weight: .bold)
                .accessibilityAddTraits(.isHeader)
            Text(hasFailed ? Self.failure : Self.reason)
                .scaledFont(14)
                .foregroundStyle(Color.quietText)
                .padding(.top, 3)
                .padding(.bottom, 6)
            ForEach(options) { series in
                Button {
                    withHapticFeedback { withAnimation(.snappy) { (picked, hasFailed) = (series.id, false) } }
                    Task {
                        guard await !onPick(series) else { return }
                        withAnimation(.snappy) { (picked, hasFailed) = (nil, true) }
                        AccessibilityNotification.Announcement(Self.failure).post()
                    }
                } label: { row(series) }
                    .buttonStyle(.plain)
                    .disabled(picked != nil)
                    .accessibilityAddTraits(series.id == picked ?? current ? .isSelected : [])
                    .accessibilityIdentifier(AccessibilityIdentifiers.Library.seriesOption)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 16)
        .padding(.top, 15)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(cornerRadius: 22)
    }

    private static var reason: String {
        NSLocalizedString("Hardcover lists this book in several series.", comment: "Collection page: why the listener is asked which one they follow")
    }

    private static var failure: String {
        NSLocalizedString("Hardcover did not answer. Try again in a moment.", comment: "Collection page: the series could not be changed")
    }

    private func row(_ series: HardcoverAPI.SeriesRef) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(series.name).scaledFont(16, weight: .semibold).wrapsWhenLarge(2)
                if let count = series.mainCount {
                    Text(String(format: NSLocalizedString("%d books", comment: "Number of books in a collection"), count))
                        .scaledFont(13.5)
                        .foregroundStyle(Color.quietText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if series.id == picked ?? current {
                Image(systemName: "checkmark")
                    .scaledSymbol(16, weight: .bold)
                    .foregroundStyle(Color.okGreen)
                    .accessibilityHidden(true)
                    .transition(.scale)
            }
        }
        .frame(minHeight: 58)
        .overlay(alignment: .bottom) { if series.id != options.last?.id { RowHairline() } }
        .contentShape(Rectangle())
    }
}
