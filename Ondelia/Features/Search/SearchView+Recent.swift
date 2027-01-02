import SwiftUI

// MARK: - The last searches that led to a book
extension SearchView {
    /// Kept short: beside the fold, these are listed under the filter.
    static let recentLimit = 5

    var recents: [String] {
        recentSearches.split(separator: "\n").map(String.init)
    }

    /// The query that led to a tapped book, at the top of the recent searches.
    func rememberSearch() {
        let term = debouncedQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return }
        let others = recents.filter { $0.caseInsensitiveCompare(term) != .orderedSame }
        recentSearches = ([term] + others).prefix(Self.recentLimit).joined(separator: "\n")
    }

    /// Their title with a way to forget them, then one row each.
    @ViewBuilder var recentSearchRows: some View {
        HStack {
            SectionLabel(NSLocalizedString("Recent", comment: "Collections sort: in progress, then recently played"))
                .accessibilityAddTraits(.isHeader)
            Button {
                withHapticFeedback { recentSearches = "" }
            } label: {
                Text(NSLocalizedString("Clear", comment: "Clear filters short label")).scaledFont(15, weight: .semibold)
            }
            .buttonStyle(.text)
            .accentText()
            .accessibilityLabel(NSLocalizedString("Clear Recent Searches", comment: "Search: forget the last searches"))
        }
        ForEach(recents, id: \.self) { term in
            Button {
                withHapticFeedback { query = term }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "clock.arrow.circlepath")
                        .foregroundStyle(Color.quietText)
                        .accessibilityHidden(true)
                    Text(term).frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "arrow.up.left").foregroundStyle(.tertiary).accessibilityHidden(true)
                }
                .scaledFont(15)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}
