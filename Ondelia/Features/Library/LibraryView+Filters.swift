import SwiftUI

// MARK: - What the shelf is narrowed to
extension LibraryView {
    /// What the shelf is narrowed to, each a tap away from everything again.
    @ViewBuilder
    var activeFilters: some View {
        if filterOption != .all || person != nil {
            HStack(spacing: 9) {
                if filterOption != .all {
                    LibraryFilterChip(name: filterOption.displayName, hint: NSLocalizedString("Shows all audiobooks again", comment: "Library: removes the filter")) {
                        filterOption = .all
                    }
                }
                if let person {
                    LibraryFilterChip(name: person.name, hint: NSLocalizedString("Shows everyone’s audiobooks again", comment: "Library: removes the author or narrator filter")) {
                        self.person = nil
                    }
                }
            }
        }
    }

    /// The filters, by name, when they leave nothing on a shelf that has audiobooks.
    func narrowedToNothing(_ shelf: LibraryShelf.Content) -> String? {
        let names = [filterOption == .all ? nil : filterOption.displayName, person?.name].compactMap { $0 }
        guard !names.isEmpty, !isShelfEmpty, shelfEntries(shelf.books).isEmpty else { return nil }
        return names.joined(separator: " · ")
    }

    func nothingMatches(_ filters: String) -> some View {
        ContentUnavailableView {
            Label(
                NSLocalizedString("No Audiobooks", comment: "Library: nothing passes the filter"),
                systemImage: "line.3.horizontal.decrease"
            )
        } description: {
            Text(String(
                format: NSLocalizedString("Nothing in your library matches “%@”.", comment: "Library: nothing passes the filter, by its name"),
                filters
            ))
            .foregroundStyle(Color.quietText)
        } actions: {
            Button(NSLocalizedString("Show All", comment: "Library: remove the filters that leave nothing")) {
                withHapticFeedback {
                    filterOption = .all
                    person = nil
                }
            }
            .buttonStyle(.glass)
        }
    }
}

/// A filter in force; a tap removes it.
struct LibraryFilterChip: View {
    let name: String
    let hint: String
    let onRemove: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            withHapticFeedback {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { onRemove() }
            }
        } label: {
            HStack(spacing: 6) {
                Text(name).lineLimit(1)
                Image(systemName: "xmark").scaledSymbol(9, weight: .bold).opacity(0.6)
            }
            .accentText()
            .glassPill(height: 34, tinted: true)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityHint(hint)
    }
}
