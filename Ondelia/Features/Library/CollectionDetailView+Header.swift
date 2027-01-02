import LibraryModels
import SwiftUI
import TipKit

// MARK: - The menu
extension CollectionDetailContent {
    var moreMenu: some View {
        Menu { menuItems } label: {
            // In its pane the button is ours to draw; in a bar it is the system's.
            if embedded {
                Image(systemName: "ellipsis")
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
                    .glassEffect(.regular, in: Circle())
            } else {
                Image(systemName: "ellipsis")
            }
        }
            .simultaneousGesture(TapGesture().onEnded { withHapticFeedback {} })
            .popoverTip(AutoContinueTip())
            .accessibilityLabel(NSLocalizedString("More", comment: "Book actions menu"))
    }

    @ViewBuilder
    var menuItems: some View {
        CollectionStreamAllButton(group: group)
        CollectionUpNextButton(group: group)
        Toggle(isOn: Binding(
            get: { collection.autoContinue },
            set: { manager.setAutoContinue($0, for: collection) }
        )) {
            Text(NSLocalizedString("Play Back to Back", comment: "Collection toggle: chain the books"))
            Text(NSLocalizedString("The next book starts when this one ends", comment: "Collection toggle explanation"))
        }
        Divider()
        Menu {
            ForEach(CollectionSort.allCases.filter { $0 != .seriesPosition || group.isSeries }, id: \.rawValue) { sort in
                Button { withHapticFeedback { manager.setSort(sort, for: collection) } } label: {
                    if collection.sort == sort {
                        Label(sort.displayName, systemImage: "checkmark")
                    } else {
                        Text(sort.displayName)
                    }
                }
            }
        } label: {
            Label(NSLocalizedString("Sort by", comment: "Search sort picker label"), systemImage: "arrow.up.arrow.down")
        }
        if !group.isSeries {
            Button { onRename(collection) } label: {
                Label(NSLocalizedString("Rename", comment: "Rename button"), systemImage: "pencil")
            }
        }
        RemoveCollectionButton(group: group) { onDelete(collection) }
    }
}

/// Deletes a collection made by hand. A series, a server's or Hardcover's, is hidden, which is what deleting it
/// does (`deleteCollection`).
struct RemoveCollectionButton: View {
    let group: CollectionGroup
    let action: () -> Void

    var body: some View {
        Button(role: .destructive, action: action) {
            if group.isSeries || group.serverSeries != nil {
                Label(NSLocalizedString("Hide", comment: "Hide a server audiobook, series or author"), systemImage: "eye.slash")
            } else {
                Label(NSLocalizedString("Delete Collection", comment: "Delete a collection, keeping its books"), systemImage: "trash")
            }
        }
        .tint(.red)
    }
}

/// Plays what is left of a collection, where some of it is on a server. In the same menus as Up Next.
struct CollectionStreamAllButton: View {
    let group: CollectionGroup

    var body: some View {
        if group.isStreamed { AudiobookShelfStreamAllButton(group: group) }
    }
}

/// Adds what is left of a collection to the end of Up Next, or takes it back out. In the menu of
/// its page and in the one a long press on it opens; not there once it has been heard whole.
struct CollectionUpNextButton: View {
    let group: CollectionGroup

    var body: some View {
        if group.isInUpNext {
            Button { withHapticFeedback { group.removeFromUpNext() } } label: {
                Label(NSLocalizedString("Remove from “Up Next”", comment: "Take an audiobook or a collection out of Up Next"), systemImage: "text.badge.minus")
            }
        } else if !group.toHear.isEmpty {
            Button { withHapticFeedback { group.addToUpNext(next: false) } } label: {
                Label(NSLocalizedString("Add to “Up Next”", comment: "Put an audiobook or a collection in Up Next"), systemImage: "text.badge.plus")
            }
        }
    }
}
