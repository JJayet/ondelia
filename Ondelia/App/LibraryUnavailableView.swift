import LibraryModels
import SwiftData
import SwiftUI

/// Shown when the store fails to open. Restore otherwise lives in Settings, which needs the
/// open store, so the latest backup is offered here: this is the case backups exist for.
struct LibraryUnavailableView: View {
    let errorMessage: String
    @State private var latestBackup: (url: URL, date: Date)?
    @State private var confirmsRestore = false
    @State private var restoreError: String?

    var body: some View {
        ContentUnavailableView {
            Label(
                NSLocalizedString("Library Unavailable", comment: "SwiftData startup failure title"),
                systemImage: "externaldrive.badge.exclamationmark"
            )
        } description: {
            Text(
                String(
                    format: NSLocalizedString(
                        "Your library could not be opened. Your files have not been deleted.\n%@",
                        comment: "SwiftData startup failure description"
                    ),
                    errorMessage
                )
            )
        } actions: {
            Button(NSLocalizedString("Try Again", comment: "Retry SwiftData startup button")) {
                SwiftDataController.shared.retryInitialization()
            }
            .foregroundStyle(Color.onAccent)
            .buttonStyle(.borderedProminent)
            if let latestBackup {
                Button(String(
                    format: NSLocalizedString(
                        "Restore Backup from %@",
                        comment: "Library unavailable: restore the latest backup button, %@ is its date"
                    ),
                    latestBackup.date.formatted(date: .abbreviated, time: .shortened)
                )) {
                    confirmsRestore = true
                }
            }
        }
        .onAppear { latestBackup = DatabaseBackupService.availableBackups().first }
        .confirmationDialog(
            NSLocalizedString("Restore this backup?", comment: "Restore confirmation title"),
            isPresented: $confirmsRestore,
            titleVisibility: .visible
        ) {
            Button(NSLocalizedString("Restore", comment: "Restore button"), role: .destructive) { restore() }
            Button(NSLocalizedString("Cancel", comment: "Cancel button"), role: .cancel) {}
        } message: {
            Text(NSLocalizedString(
                "Restoring replaces your current progress, bookmarks and chapters with the ones in the backup. Your audio files are not touched.",
                comment: "Backup restore explanation"
            ))
        }
        .alert(
            NSLocalizedString("Restore Failed", comment: "Restore failure alert title"),
            isPresented: Binding(get: { restoreError != nil }, set: { if !$0 { restoreError = nil } }),
            presenting: restoreError
        ) { _ in
            Button(NSLocalizedString("OK", comment: "OK button")) {}
        } message: { message in
            Text(message)
        }
    }

    /// Staged like a restore from Settings; nothing has the store open here, so the retry that
    /// follows swaps it in at once (`applyStagedRestore`) instead of waiting for a relaunch.
    private func restore() {
        guard let latestBackup else { return }
        // The URL `SwiftDataController` opens: the default store for the current schema.
        let storeURL = ModelConfiguration(schema: Schema(versionedSchema: IsoraCurrentSchema.self)).url
        do {
            try DatabaseBackupService.restore(latestBackup.url, storeURL: storeURL)
            SwiftDataController.shared.retryInitialization()
        } catch {
            restoreError = error.localizedDescription
        }
    }
}
