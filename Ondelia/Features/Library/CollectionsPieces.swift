import SwiftUI

/// The search of the Collections screen where the navigation bar's would run across a fold.
struct CollectionSearchField: View {
    @Binding var query: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.quietText).accessibilityHidden(true)
            TextField(NSLocalizedString("Search Collections", comment: "Collections screen: search field prompt"), text: $query)
                .textFieldStyle(.plain)
                .frame(minHeight: 44)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Color.quietText).frame(width: 44, height: 44)
                }
                .buttonStyle(.text)
                .accessibilityLabel(NSLocalizedString("Clear", comment: "Clear button"))
            }
        }
        .padding(.leading, 13)
        .padding(.trailing, query.isEmpty ? 13 : 0)
        .background(Color.quietFill, in: Capsule())
    }
}

/// No collection passes the search, or there is none yet.
struct NoCollectionsView: View {
    let query: String

    var body: some View {
        if query.isEmpty {
            ContentUnavailableView(
                NSLocalizedString("No Collections Yet", comment: "Collections screen: there is none"),
                systemImage: "folder",
                description: Text(NSLocalizedString(
                    "To make one, touch and hold an audiobook, then choose Add to Collection.",
                    comment: "Collections screen: there is none, how to make the first"
                ))
            )
        } else {
            ContentUnavailableView.search(text: query)
        }
    }
}

/// Over the series and collections of a server that have no audiobook in the Library.
struct ServerOnlyLabel: View {
    let count: Int

    var body: some View {
        Label(
            String(
                format: NSLocalizedString("On the server, none here · %d", comment: "Collections screen: server series and collections with no book in the Library"),
                count
            ),
            systemImage: "icloud"
        )
        .scaledFont(13, weight: .semibold)
        .foregroundStyle(Color.quietText)
        .accessibilityAddTraits(.isHeader)
        .padding(.top, 18)
        .padding(.bottom, 4)
    }
}
