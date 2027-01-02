import SwiftUI

// MARK: - Over the results: what is searched, and in which order
extension SearchView {
    var header: some View {
        HStack(spacing: 0) {
            // It scrolls: the four names do not fit a phone in every language.
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(SearchFilter.allCases, id: \.self) { choice in
                        ChoiceChip(title: choice.label, isChosen: filter == choice) { filter = choice }
                    }
                }
            }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(NSLocalizedString("Filter", comment: "Search filter picker label"))

            Menu {
                Picker(NSLocalizedString("Sort by", comment: "Search sort picker label"), selection: $sort) {
                    ForEach(SearchSort.allCases, id: \.self) { s in Text(s.label).tag(s) }
                }
            } label: {
                Image(systemName: "arrow.up.arrow.down").frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(NSLocalizedString("Sort by", comment: "Search sort picker label"))
            .accessibilityValue(sort.label)

            if filtersActive {
                Button {
                    withHapticFeedback { resetFilters() }
                } label: {
                    Image(systemName: "xmark.circle").foregroundStyle(.tint).frame(width: 44)
                }
                .buttonStyle(.text)
                .accessibilityLabel(NSLocalizedString("Clear Filters", comment: "Clear filters button"))
            }
        }
        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 8))
    }

    func resetFilters() {
        filter = .all
        sort = .relevance
    }
}
