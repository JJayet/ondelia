//
//  IsoraApp.swift
//  Isora
//
//  Created by Jonathan Jayet on 14/08/2025.
//

import SwiftUI
import SwiftData
import WidgetKit

@main
struct IsoraApp: App {
    // Only there to serve `INPlayMediaIntent`; see `AppDelegate`.
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    // Use StateObject for proper SwiftUI lifecycle management
    private let swiftDataController = SwiftDataController.shared
    private let globalAudioManager = GlobalAudioManager.shared
    @State private var playbackCommandCoordinator = PlaybackCommandCoordinator()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        AppTips.configure()
        SettingsSync.start()
    }

    var body: some Scene {
        WindowGroup {
            // Show a loading view only during initial SwiftData loading
            if swiftDataController.isLoading {
                // Optimized loading view that doesn't block
                VStack(spacing: 16) {
                    ProgressView()
                        .scaleEffect(1.2)
                        .progressViewStyle(.circular)
                    Text(NSLocalizedString("Starting up...", comment: "App startup loading message"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(.systemBackground))
            } else if let errorMessage = swiftDataController.loadErrorMessage {
                LibraryUnavailableView(errorMessage: errorMessage)
            } else if swiftDataController.isLoaded {
                // Main app content - loads immediately once SwiftData setup is complete
                MainTabView()
                    #if DEBUG
                    .uiTestDynamicTypeSize()
                    #endif
                    .modelContainer(swiftDataController.container)
                    .onAppear {
                        // Initialize widgets on app startup
                        WidgetCenter.shared.reloadAllTimelines()
                        globalAudioManager.restoreCheckpoint()
                        playbackCommandCoordinator.consumePendingCommand()
                        PlaybackCommands.preloadBookInProgress()
                        // One activation for the process; the service resumes any transfer the
                        // last launch left in its queue.
                        WatchSyncService.shared.activate()
                    }
                    .onChange(of: scenePhase) { _, phase in
                        switch phase {
                        case .active: handleAppDidBecomeActive()
                        case .inactive, .background: handleAppWillResignActive()
                        @unknown default: break
                        }
                    }
                    .alert(
                        NSLocalizedString("Could not save", comment: "SwiftData save failure title"),
                        isPresented: Binding(
                            get: { swiftDataController.saveErrorMessage != nil },
                            set: { if !$0 { swiftDataController.saveErrorMessage = nil } }
                        ),
                        presenting: swiftDataController.saveErrorMessage
                    ) { _ in
                        Button(NSLocalizedString("OK", comment: "OK button")) {}
                    } message: { message in
                        Text(
                            String(
                                format: NSLocalizedString(
                                    "Your progress and bookmarks may not have been recorded.\n%@",
                                    comment: "SwiftData save failure description"
                                ),
                                message
                            )
                        )
                    }
            }
        }
        // Hardware keyboard on iPad, menu bar on Mac.
        .commands {
            PlaybackMenuCommands()
            SettingsCommands()
        }

        SettingsWindow()
    }

    private func handleAppWillResignActive() {
        globalAudioManager.persistProgressIfPlaying()
        swiftDataController.save()
    }
    
    private func handleAppDidBecomeActive() {
        playbackCommandCoordinator.consumePendingCommand()
        MediaIntentDonations.refreshUserContext()
        // Files can be handed over while the app is in the background.
        AudiobookManager.shared.importInboxFiles()
        // Another device may have signed in to AudiobookShelf, or out, meanwhile.
        AudiobookShelfService.shared.reload()
        // The book stayed loaded, so nothing pulled it: another client may have moved it on.
        let paused = globalAudioManager.isPlaying() ? nil : globalAudioManager.currentAudiobook
        Task {
            if let paused { await AudiobookShelfService.shared.pullProgress(for: paused) }
            await AudiobookShelfService.shared.sendAllSessions()
            await AudiobookShelfService.shared.refreshListening()
            // Away for days: "Previously…" is ready by the time it is wanted.
            if let paused { await ChapterNotes.shared.prepareRecap(of: paused) }
        }
        // A finish whose Hardcover status push failed has no later progress write to retry it.
        for book in AudiobookManager.shared.audiobooks
        where book.isFinished && (book.hardcover?.status ?? .read) < .read {
            Task { await HardcoverService.shared.syncProgress(for: book) }
        }
        WatchSyncService.shared.sendServerAccount()
        // Refresh Now Playing info when app becomes active. Not `resumePlayback`: that applies
        // the smart rewind, which turned every unlock into a two-second stutter.
        if globalAudioManager.isPlaying() {
            // The Library and the statistics show what was saved last.
            globalAudioManager.persistProgressIfPlaying()
            globalAudioManager.playbackStateDidChange()
        }
    }
}
