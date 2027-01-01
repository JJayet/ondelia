//
//  IsoraWatchApp.swift
//  IsoraWatch Watch App
//
//  Created by Jonathan Jayet on 06/09/2026.
//

import LibraryModels
import SwiftData
import SwiftUI

@main
struct IsoraWatchApp: App {
    init() {
        #if DEBUG
        do {
            try WatchUITestBootstrap.prepareIfRequested(context: WatchLibraryStore.shared.context)
        } catch {
            Log.store.error("❌ WatchUITestBootstrap: \(error.localizedDescription)")
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .task { PhoneSyncService.shared.activate() }
        }
        .modelContainer(WatchLibraryStore.shared.container)
    }
}
