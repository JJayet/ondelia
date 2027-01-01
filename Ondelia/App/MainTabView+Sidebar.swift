import AudiobookShelfClient
import LibraryModels
import SwiftUI

// MARK: - The tabs as a sidebar: iPad and Mac

extension MainTabView {
    /// What the covers in the sidebar depend on.
    var sidebarCoversKey: [Int] {
        [audiobookManager.libraryVersion, CoverRevision.shared.value, horizontalSizeClass == .regular ? 1 : 0]
    }

    @TabContentBuilder<String>
    var collectionTabs: some TabContent<String> {
        TabSection(NSLocalizedString("Collections", comment: "Section title for collections")) {
            ForEach(audiobookManager.collections, id: \.id) { collection in
                // A server series or collection counts the server's books, not only the
                // Library's: one joined book of sixteen reads as 16.
                let server = AudiobookShelfCatalog.shared.seriesByCollection[collection.id]
                Tab(value: "collection:\(collection.id.uuidString)") {
                    LibraryView(collection: collection).offersReadUndo().reportsSidebar($showsSidebar)
                } label: {
                    if let cover = sidebarCovers[collection] {
                        Label { Text(collection.name) } icon: { Image(uiImage: cover) }
                    } else {
                        Label(collection.name, systemImage: Self.sidebarIcon(collection, server: server))
                    }
                }
                .badge(max(collection.bookIDs.count, server?.books?.count ?? 0))
            }
        }
        .tabPlacement(.sidebarOnly)
    }

    /// A series, Hardcover's or a server's, gets the shelf of books; a server collection the
    /// stack its Library card shows; a hand-made collection the folder.
    static func sidebarIcon(_ collection: CollectionModel, server: AudiobookShelfAPI.Series?) -> String {
        if let server { return server.isServerCollection ? "rectangle.stack" : "books.vertical" }
        return collection.isSeries ? "books.vertical" : "folder"
    }
}

extension View {
    /// Whether the tabs are a sidebar at the moment, which only what a tab shows can tell.
    func reportsSidebar(_ isSidebar: Binding<Bool>) -> some View { modifier(SidebarReader(isSidebar: isSidebar)) }
}

private struct SidebarReader: ViewModifier {
    @Binding var isSidebar: Bool
    @Environment(\.tabBarPlacement) private var placement
    @Environment(\.windowTop) private var windowTop
    @State private var top: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .environment(\.tabsInset, placement == .topBar ? max(top - windowTop, 0) : 0)
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { top = $0 }
            .onChange(of: placement, initial: true) { _, placement in isSidebar = placement == .sidebar }
    }
}

/// Under the sidebar's tabs: the Hardcover sync state, the import button and, on a Mac, Settings.
struct SidebarFooterView: View {
    let onImport: () -> Void
    let onSettings: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Text(verbatim: "Hardcover ·")
                    .scaledFont(11.5)
                    .foregroundStyle(.secondary)
                HardcoverStatusLine()
            }
            .padding(.bottom, 4)
            Button(action: onImport) {
                Label(NSLocalizedString("Import Files", comment: "Sidebar: import audiobook files"), systemImage: "square.and.arrow.down")
                    .scaledFont(13.5, weight: .medium)
            }
            .foregroundStyle(.secondary)
            if let onSettings {
                Button(action: onSettings) {
                    Label(NSLocalizedString("Settings", comment: "Settings tab title"), systemImage: "gear")
                        .scaledFont(13.5, weight: .medium)
                }
                .accessibilityIdentifier(AccessibilityIdentifiers.TabBar.settingsTab)
            }
        }
        .buttonStyle(.text)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Under the rows above, which the system insets and this bar it does not.
        .padding(.horizontal, Platform.isMac ? 8 : 34)
        // The bar sits flush on the window edge on the Mac; without this the import row is cut.
        .padding(.top, 6)
        .padding(.bottom, 4)
    }
}
