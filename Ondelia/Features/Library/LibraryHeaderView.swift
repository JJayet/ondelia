import SwiftUI

struct LibraryHeaderView: View {
    @Binding var viewMode: LibraryView.ViewMode
    @Binding var sortOption: LibraryView.SortOption
    @Binding var filterOption: LibraryView.FilterOption
    @Binding var gridColumns: Int
    @Binding var person: LibraryPerson?
    let onBrowsePeople: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            choices
            if let person { personChip(person) }
        }
    }

    private var choices: some View {
        HStack(spacing: 9) {
            Menu {
                ForEach(LibraryView.FilterOption.allCases, id: \.rawValue) { option in
                    Button(option.displayName) {
                        withHapticFeedback {
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { filterOption = option }
                        }
                    }
                }
                Divider()
                Button(
                    NSLocalizedString("Author or Narrator…", comment: "Library filter: pick a person"),
                    systemImage: "person",
                    action: onBrowsePeople
                )
            } label: {
                chip(filterOption.displayName, tinted: true)
            }
            // The chip's own text is the choice, so the menu needs a name of its own.
            .accessibilityLabel(NSLocalizedString("Filter", comment: "Search filter picker label"))
            .accessibilityValue(filterOption.displayName)

            Menu {
                ForEach(LibraryView.SortOption.allCases, id: \.rawValue) { option in
                    Button(option.displayName) {
                        withHapticFeedback {
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { sortOption = option }
                        }
                    }
                }
            } label: {
                chip(sortOption.displayName, tinted: false)
            }
            .accessibilityLabel(NSLocalizedString("Sort by", comment: "Search sort picker label"))
            .accessibilityValue(sortOption.displayName)
            .accessibilityIdentifier(AccessibilityIdentifiers.Library.sortButton)

            Spacer(minLength: 0)

            Menu {
                Section(NSLocalizedString("Grid density", comment: "Grid density menu title")) {
                    ForEach(LibraryView.gridDensityChoices, id: \.self) { count in
                        Button {
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) {
                                gridColumns = count
                                if viewMode == .list { viewMode = .grid }
                            }
                        } label: {
                            HStack {
                                Text(LibraryView.gridDensityName(count))
                                if gridColumns == count {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
            } label: {
                Image(systemName: viewMode.icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            } primaryAction: {
                withHapticFeedback {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) {
                        viewMode = viewMode.next(wide: horizontalSizeClass == .regular)
                    }
                }
            }
            .accessibilityLabel(
                String(
                    format: NSLocalizedString("Show %@", comment: "Switch library view; argument is the mode name"),
                    viewMode.next(wide: horizontalSizeClass == .regular).displayName
                )
            )
            .accessibilityValue(viewMode == .grid ? Text(LibraryView.gridDensityName(gridColumns)) : Text(verbatim: ""))
            .accessibilityIdentifier(AccessibilityIdentifiers.Library.viewModeToggle)
        }
    }

    /// Whose audiobooks the shelf shows; a tap goes back to everyone's.
    private func personChip(_ person: LibraryPerson) -> some View {
        Button {
            withHapticFeedback {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { self.person = nil }
            }
        } label: {
            HStack(spacing: 6) {
                Text(person.name).lineLimit(1)
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).opacity(0.6)
            }
            .foregroundStyle(.tint)
            .glassPill(height: 34, tinted: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(person.name)
        .accessibilityHint(NSLocalizedString("Shows everyone’s audiobooks again", comment: "Library: removes the author or narrator filter"))
    }

    /// Filter and sort read as glass pills, the tinted one carrying the active filter.
    private func chip(_ title: String, tinted: Bool) -> some View {
        HStack(spacing: 6) {
            Text(title)
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .bold))
                .opacity(0.6)
        }
        .foregroundStyle(tinted ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
        .glassPill(height: 34, tinted: tinted)
    }
}
