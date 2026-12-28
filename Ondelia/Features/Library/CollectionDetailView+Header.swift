import LibraryModels
import SwiftUI
import TipKit

// MARK: - The menu
extension CollectionDetailContent {
    var moreMenu: some View {
        Menu { menuItems } label: { Image(systemName: "ellipsis") }
            .simultaneousGesture(TapGesture().onEnded { withHapticFeedback {} })
            .popoverTip(AutoContinueTip())
            .accessibilityLabel(NSLocalizedString("More", comment: "Book actions menu"))
    }

    @ViewBuilder
    var menuItems: some View {
        CollectionUpNextButton(group: group)
        Toggle(isOn: Binding(
            get: { collection.autoContinue },
            set: { manager.setAutoContinue($0, for: collection) }
        )) {
            Text(NSLocalizedString("Play back to back", comment: "Collection toggle: chain the books"))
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
        Button(role: .destructive) { onDelete(collection) } label: {
            Label(NSLocalizedString("Delete Collection", comment: "Delete a collection, keeping its books"), systemImage: "trash")
        }
        .tint(.red)
    }
}

/// Adds what is left of a collection to the end of Up Next, or takes it back out. In the menu of
/// its page and in the one a long press on it opens; not there once it has been heard whole.
struct CollectionUpNextButton: View {
    let group: CollectionGroup

    var body: some View {
        if group.isInUpNext {
            Button { withHapticFeedback { group.removeFromUpNext() } } label: {
                Label(NSLocalizedString("Remove from Queue", comment: "Remove from queue button"), systemImage: "text.badge.minus")
            }
        } else if !group.toHear.isEmpty {
            Button { withHapticFeedback { group.addToUpNext(next: false) } } label: {
                Label(NSLocalizedString("Add to Queue", comment: "Add to queue button"), systemImage: "text.badge.plus")
            }
        }
    }
}
