import LibraryModels
import SwiftUI
import TipKit

/// What the paired watch is holding, and the one button that empties it. Absent entirely when
/// no watch is paired.
struct WatchSettingsSection: View {
    private let sync = WatchSyncService.shared
    @State private var isConfirmingClear = false

    var body: some View {
        if sync.isPaired && sync.isWatchAppInstalled {
            TipView(WatchTip())
            SettingsSection(title: String(localized: "Apple Watch")) {
                if held.isEmpty {
                    SettingsRow(title: String(localized: "Nothing on the watch"))
                } else {
                    ForEach(held, id: \.id) { book in
                        SettingsRow(title: book.title ?? AudiobookModel.unknownTitle) {
                            SettingsValue(text: String(localized: "\(book.count) chapters"), chevron: false)
                        }
                        SettingsDivider()
                    }

                    Button { withHapticFeedback { isConfirmingClear = true } } label: {
                        SettingsRow(title: String(localized: "Clear Watch"), titleColor: .deleteRed)
                    }
                    .buttonStyle(.plain)
                    .alert(
                        NSLocalizedString("Clear the watch?", comment: "Settings: confirmation before erasing everything on the watch"),
                        isPresented: $isConfirmingClear
                    ) {
                        Button(NSLocalizedString("Clear Watch", comment: "Settings: erase everything on the watch"), role: .destructive) {
                            withHapticFeedback { sync.clearWatch() }
                        }
                        Button(NSLocalizedString("Cancel", comment: "Cancel button"), role: .cancel) {}
                    } message: {
                        Text(NSLocalizedString(
                            "The audiobooks on your Apple Watch are deleted from it. Those on this device stay.",
                            comment: "Settings: what erasing everything on the watch does"
                        ))
                    }
                }
            }
        }
    }

    private struct HeldBook {
        let id: UUID
        let title: String?
        let count: Int
    }

    private var held: [HeldBook] {
        sync.chaptersOnWatch
            .filter { !$0.value.isEmpty }
            .map { HeldBook(id: $0.key, title: sync.book($0.key)?.title, count: $0.value.count) }
            .sorted { ($0.title ?? "") < ($1.title ?? "") }
    }
}
