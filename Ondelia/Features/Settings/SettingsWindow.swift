import SwiftUI

/// On a Mac, Settings is a small window of its own, over whatever is being listened to.
struct SettingsWindow: Scene {
    static let id = "settings"
    private let store = SwiftDataController.shared
    private let themeManager = ThemeManager.shared

    var body: some Scene {
        // Opened with a value, always the same: the window already open comes to the front instead of
        // another one.
        WindowGroup(NSLocalizedString("Settings", comment: "Settings view title"), id: Self.id, for: String.self) { _ in
            if store.isLoaded {
                SettingsView(isWindow: true)
                    .frame(minWidth: 520, minHeight: 420)
                    .modelContainer(store.container)
                    .tint(themeManager.accentColor.color)
                    .preferredColorScheme(themeManager.currentTheme.colorScheme)
            }
        }
        .defaultSize(width: 620, height: 640)
        .windowResizability(.contentMinSize)
        // A link or a file goes to the Library's window.
        .handlesExternalEvents(matching: [])
    }
}

extension OpenWindowAction {
    @MainActor
    func settings() { callAsFunction(id: SettingsWindow.id, value: SettingsWindow.id) }
}

/// "Settings…" in the Mac's menu bar, and its ⌘,
struct SettingsCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        if Platform.isMac {
            CommandGroup(replacing: .appSettings) {
                Button(NSLocalizedString("Settings…", comment: "Mac menu bar: open the Settings window")) {
                    openWindow.settings()
                }
                .keyboardShortcut(",", modifiers: .command)
            }
        }
    }
}
