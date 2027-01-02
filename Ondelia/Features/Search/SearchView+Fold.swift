import SwiftUI

// MARK: - Either side of the fold (design 12)
//
// iPhone Duo: the field, the filter as a list with its counts (four segments do not fit half a
// screen), the sort and the recent searches on the left; the answer on the right.
extension SearchView {
    var foldQuestion: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(NSLocalizedString("Search", comment: "Search view title"))
                    .scaledFont(34, weight: .bold)
                    .padding(.top, 18)

                field.padding(.top, 16)

                SectionLabel(NSLocalizedString("Filter", comment: "Search filter picker label"))
                    .padding(.top, 22)
                    .padding(.bottom, 8)
                filterList

                HStack {
                    Text(NSLocalizedString("Sort by", comment: "Search sort picker label"))
                    Spacer()
                    Picker(NSLocalizedString("Sort by", comment: "Search sort picker label"), selection: $sort) {
                        ForEach(SearchSort.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .labelsHidden()
                }
                .padding(.leading, 18)
                .padding(.trailing, 6)
                .frame(minHeight: 52)
                .card(cornerRadius: 22)
                .padding(.top, 14)

                if !recents.isEmpty {
                    VStack(alignment: .leading, spacing: 0) { recentSearchRows }.padding(.top, 10)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
    }

    private var field: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.quietText).accessibilityHidden(true)
            TextField(NSLocalizedString("Search", comment: "Search view title"), text: $query)
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($isSearchFocused)
            if !query.isEmpty {
                Button {
                    withHapticFeedback { query = "" }
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Color.quietText).frame(width: 44)
                }
                .buttonStyle(.text)
                .accessibilityLabel(NSLocalizedString("Clear", comment: "Clear filters short label"))
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, query.isEmpty ? 14 : 0)
        .frame(minHeight: 44)
        .background(Color.quietFill, in: Capsule())
    }

    private var filterList: some View {
        VStack(spacing: 0) {
            ForEach(SearchFilter.allCases, id: \.self) { choice in
                Button {
                    withHapticFeedback { filter = choice }
                } label: {
                    HStack {
                        Text(choice.label)
                        Spacer()
                        Text(verbatim: "\(entries(for: choice).count)")
                            .monospacedDigit()
                            .foregroundStyle(Color.quietText)
                        Image(systemName: "checkmark")
                            .scaledSymbol(13, weight: .bold)
                            .foregroundStyle(.tint)
                            .opacity(filter == choice ? 1 : 0)
                            .frame(minWidth: 20)
                            .accessibilityHidden(true)
                    }
                    .scaledFont(16)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 50)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(filter == choice ? .isSelected : [])
                if choice != SearchFilter.allCases.last { Divider().padding(.leading, 18) }
            }
        }
        .card(cornerRadius: 22)
    }

    // MARK: Answer

    @ViewBuilder
    func foldAnswer(_ results: [LibraryEntry]) -> some View {
        if debouncedQuery.isEmpty {
            // Centred in its half, not on the whole screen.
            emptyPrompt.frame(maxHeight: .infinity)
        } else {
            let authors = matchedAuthors(in: results)
            List {
                if results.isEmpty {
                    noResults
                } else {
                    Text(String(
                        format: NSLocalizedString("%d books · %d results", comment: "Search: books searched and how many matched"),
                        entries(for: filter).count,
                        results.count
                    ))
                    .scaledFont(13)
                    .foregroundStyle(Color.quietText)
                    .listRowSeparator(.hidden)

                    if let pickedAuthor {
                        Button {
                            withHapticFeedback { self.pickedAuthor = nil }
                        } label: {
                            Label(pickedAuthor, systemImage: "xmark.circle.fill")
                                .glassPill(height: 34, tinted: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(String(format: NSLocalizedString("Written by %@", comment: "Book detail: author credit"), pickedAuthor))
                        .accessibilityHint(NSLocalizedString("Clear", comment: "Clear filters short label"))
                        .listRowSeparator(.hidden)
                    } else if !authors.isEmpty {
                        Section(NSLocalizedString("Authors", comment: "Search: authors section")) {
                            ForEach(authors, id: \.name) { author in authorRow(author.name, books: author.books) }
                        }
                    }
                    Section(NSLocalizedString("Books", comment: "Collection detail: books section")) {
                        resultRows(results)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
    }

    /// Authors whose name holds the query, with how many results are theirs: they come first.
    private func matchedAuthors(in results: [LibraryEntry]) -> [(name: String, books: Int)] {
        let q = normalize(debouncedQuery)
        let names = results.flatMap { LibraryPerson.names(in: $0.author) }.filter { normalize($0).contains(q) }
        return Dictionary(grouping: names, by: { $0 })
            .map { (name: $0.key, books: $0.value.count) }
            .sorted { $0.books > $1.books }
    }

    /// Narrows the results to the author's books; the pill above them goes back.
    private func authorRow(_ name: String, books: Int) -> some View {
        Button {
            withHapticFeedback { pickedAuthor = name }
        } label: {
            HStack(spacing: 12) {
                Text(name.split(separator: " ").compactMap(\.first).prefix(2).map(String.init).joined())
                    .scaledSymbol(15, weight: .semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(width: 44, height: 44)
                    .background(.quaternary, in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).font(.headline)
                    Text(String(format: NSLocalizedString("%d books", comment: "AudiobookShelf: number of books in a series or by an author"), books))
                        .font(.subheadline)
                        .foregroundStyle(Color.quietText)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.tertiary).accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
