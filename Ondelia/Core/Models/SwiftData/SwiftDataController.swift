import Foundation
import LibraryModels
import SwiftData
import SwiftUI

@MainActor
@Observable
final class SwiftDataController {
    static let shared = SwiftDataController()
    
    private(set) var isLoaded = false
    private(set) var isLoading = true
    private(set) var loadErrorMessage: String?
    /// Set when a save fails. Progress and bookmarks live only in this store, so a silent
    /// failure loses them; the UI shows this and clears it.
    var saveErrorMessage: String?
    
    private var _container: ModelContainer?
    
    var container: ModelContainer {
        guard let container = _container else {
            fatalError("SwiftData container not initialized yet. Access after initialization only.")
        }
        return container
    }
    
    static let preview: SwiftDataController = inMemory()

    /// Fresh, already-loaded in-memory store (previews, tests).
    static func inMemory() -> SwiftDataController {
        let controller = SwiftDataController(initiallyLoad: false)
        do {
            let container = try buildContainer(inMemory: true)
            controller._container = container
            controller.isLoaded = true
            controller.isLoading = false
        } catch {
            fatalError("In-memory SwiftData error: \(error)")
        }
        return controller
    }
    
    @MainActor
    var context: ModelContext {
        let context = container.mainContext
        if context.author == nil { context.author = StoreAuthor.app }
        return context
    }
    
    func initializeAsync() {
        Task { @MainActor in
            do {
                self.isLoading = true
                self.isLoaded = false
                self.loadErrorMessage = nil
                // Off the main actor: a migration of a large library takes seconds, and the
                // loading screen is on the main one.
                let container = try await Task.detached(priority: .userInitiated) {
                    try Log.signposter.withIntervalSignpost("Open store") {
                        try Self.buildContainer(inMemory: false)
                    }
                }.value
                #if DEBUG
                try UITestBootstrap.prepareIfRequested(container: container)
                #endif
                self._container = container
                self.isLoaded = true
                self.isLoading = false
                Log.store.debug("✅ SwiftData loaded successfully")
                // After the store is known good, so a broken store is never copied over a good backup.
                Task.detached(priority: .utility) {
                    DatabaseBackupService.backupIfDue(container: container)
                }
            } catch {
                Log.store.error("❌ SwiftData error: \(error)")
                self.isLoading = false
                self.isLoaded = false
                self.loadErrorMessage = error.localizedDescription
            }
        }
    }

    /// Suspends until the store has finished loading, or failed to.
    func whenLoaded() async {
        await waitUntilObserved { self.isLoaded || self.loadErrorMessage != nil }
    }

    func retryInitialization() {
        guard !isLoading else { return }
        initializeAsync()
    }
    
    /// False when the changes could not be written (or there is no store yet).
    @MainActor
    @discardableResult
    func save() -> Bool {
        guard let container = _container else { return false }
        let context = container.mainContext
        guard context.hasChanges else { return true }
        do {
            try context.save()
            return true
        } catch {
            Log.store.error("❌ SwiftData save failed: \(error)")
            saveErrorMessage = error.localizedDescription
            return false
        }
    }
    
    init(initiallyLoad: Bool = true) {
        if initiallyLoad { initializeAsync() }
    }

    /// Settings toggle. Read once, when the container is built: switching needs a relaunch.
    nonisolated static let iCloudSyncKey = "sync.iCloud"
    nonisolated static let cloudKitContainerID = "iCloud.io.jayet.isora"

    nonisolated static var isICloudSyncEnabled: Bool {
        UserDefaults.standard.object(forKey: iCloudSyncKey) as? Bool ?? true
    }

    private nonisolated static func buildContainer(inMemory: Bool) throws -> ModelContainer {
        guard !inMemory, isICloudSyncEnabled else {
            return try buildContainer(inMemory: inMemory, cloudKit: .none)
        }
        do {
            return try buildContainer(inMemory: false, cloudKit: .private(cloudKitContainerID))
        } catch {
            // The store is the library. A missing entitlement or an unsupported model must not
            // stop the app from opening it; it opens without sync instead.
            Log.store.error("❌ SwiftData: CloudKit store refused, opening locally: \(error)")
            return try buildContainer(inMemory: false, cloudKit: .none)
        }
    }

    private nonisolated static func buildContainer(
        inMemory: Bool,
        cloudKit: ModelConfiguration.CloudKitDatabase
    ) throws -> ModelContainer {
        let schema = Schema(versionedSchema: IsoraCurrentSchema.self)
        let modelConfiguration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: inMemory,
            cloudKitDatabase: cloudKit
        )
        if !inMemory { DatabaseBackupService.applyStagedRestore(storeURL: modelConfiguration.url) }
        do {
            return try ModelContainer(
                for: schema,
                migrationPlan: IsoraMigrationPlan.self,
                configurations: [modelConfiguration]
            )
        } catch where !inMemory {
            Log.store.error("❌ SwiftData: store refused (\(error)), repairing")
            // The repair rewrites the file, and drops what the current entities have no place
            // for. Whatever is wrong with it, the file as it was is worth more than nothing.
            try DatabaseBackupService.setAside(storeURL: modelConfiguration.url)
            try repairUnversionedStore(at: modelConfiguration.url)
            return try ModelContainer(
                for: schema,
                migrationPlan: IsoraMigrationPlan.self,
                configurations: [modelConfiguration]
            )
        }
    }

    /// Brings a store that was opened with an unversioned partial schema back to the current
    /// entities, so the migration plan recognises it again. Older versions' backups are in that
    /// state, and a library restored from one would not open. Entities the partial
    /// schema dropped come back empty.
    nonisolated static func repairUnversionedStore(at url: URL) throws {
        let schema = Schema(IsoraCurrentSchema.models)
        _ = try ModelContainer(
            for: schema,
            configurations: [ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)]
        )
    }
}

/// Who wrote an entry of the store's history.
enum StoreAuthor {
    /// Stamped on every save this app makes, so the history can tell them from what iCloud
    /// brings in from another device.
    static let app = "app"
}
