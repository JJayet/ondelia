import LibraryModels
import SwiftUI

struct SettingsView: View {
    // State is internal (not private) so the section extensions in
    // SettingsView+Sections.swift can drive it.
    let themeManager = ThemeManager.shared
    let statistics = ReadingStatistics.shared
    @Environment(\.dismiss) private var dismiss
    @AppStorage(GlobalAudioManager.autoSleepTimerKey) var autoSleepTimer = false
    @AppStorage(TrackButtons.key) var trackButtons = TrackButtons.fallback
    @AppStorage(PauseSkip.key) var shortensPauses = false
    @AppStorage(SleepShakeMonitor.enabledKey) var shakeRestartsSleepTimer = true
    @AppStorage("library.gridColumns") var gridColumns = 3
    @State var appIcon = AppIcon.current
    @AppStorage(AudiobookManager.autoSeriesCollectionsKey) var autoSeriesCollections = true
    @AppStorage(CollectionGroup.showMissingKey) var showMissingSeriesBooks = true
    @AppStorage(GlobalAudioManager.deleteOnCompletionKey) var deleteOnCompletion = false
    @AppStorage(GlobalAudioManager.remoteScrubbingKey) var remoteScrubbing = true
    @AppStorage(GlobalAudioManager.scrubsBookKey) var scrubsBook = false
    @AppStorage(CreditsSkipMode.key) var creditsMode = CreditsSkipMode.fallback
    @AppStorage(CreditsDetector.enabledKey) var detectsCredits = true
    @State var showingGoalEditor = false
    @State var tempGoal: Double = 0
    @State var showResetStatsConfirm = false
    @State var showingBackupRestore = false
    @State var showingStorage = false
    @State var showingWhatsNew = false
    @AppStorage(SwiftDataController.iCloudSyncKey) var iCloudSync = true
    /// Whole library folder, shown beside the Storage row. Recomputed each time Settings opens.
    @State var storageBytes: Int64?
    @State var diagnosticReports: [URL] = []
    @AppStorage(OnboardingView.completedKey) var onboardingCompleted = false
    @AppStorage(AppTips.resetPendingKey) var tipsResetPending = false

    var body: some View {
        NavigationStack {
            // iPhone Duo around its fold (design 10a): two columns starting level, each group
            // whole on one side.
            FoldSplit {
                settingsColumn {
                    appearanceSection
                    iconSection
                    librarySection
                    goalsSection
                    dataSection
                }
            } secondary: {
                settingsColumn {
                    playbackSections
                    integrationsSection
                    WatchSettingsSection()
                    aboutSection
                    #if DEBUG
                    debugSection
                    #endif
                }
            } fallback: {
                // One column everywhere else; a wide window centres it instead of stretching rows.
                settingsColumn(maxWidth: 640) {
                    appearanceSection
                    iconSection
                    librarySection
                    playbackSections
                    goalsSection
                    integrationsSection
                    WatchSettingsSection()
                    dataSection
                    // TipJarSection() // Hidden until the products exist in App Store Connect.
                    aboutSection
                    #if DEBUG
                    debugSection
                    #endif
                }
            }
            .navigationTitle(NSLocalizedString("Settings", comment: "Settings view title"))
            .navigationBarTitleDisplayMode(.large)
            .alert(NSLocalizedString("Monthly Goal", comment: "Monthly goal alert title"), isPresented: $showingGoalEditor) {
                TextField(NSLocalizedString("Hours", comment: "Hours text field placeholder"), value: $tempGoal, format: .number)
                    .keyboardType(.decimalPad)

                Button(NSLocalizedString("Cancel", comment: "Cancel button"), role: .cancel) { withHapticFeedback {} }
                Button(NSLocalizedString("Save", comment: "Save button")) {
                    withHapticFeedback { statistics.updateMonthlyGoal(tempGoal * 3600) } // Convert hours to seconds
                }
            } message: {
                Text(NSLocalizedString("Set your monthly listening goal in hours", comment: "Monthly goal alert message"))
            }
            .sheet(isPresented: $showingBackupRestore) { BackupRestoreView() }
            .sheet(isPresented: $showingStorage) { StorageView() }
            .sheet(isPresented: $showingWhatsNew) { WhatsNewView() }
            .task {
                let url = AudiobookModel.libraryFolderURL
                diagnosticReports = Diagnostics.reports()
                storageBytes = await Task.detached { StorageUsage.bytes(at: url) }.value
            }
            .onPageBackground()
        }
        .alert(
            NSLocalizedString("Reset Stats?", comment: "Reset stats confirm title"),
            isPresented: $showResetStatsConfirm
        ) {
            Button(NSLocalizedString("Cancel", comment: "Cancel button"), role: .cancel) { withHapticFeedback {} }
            Button(NSLocalizedString("Reset", comment: "Reset button"), role: .destructive) {
                withHapticFeedback { statistics.resetAll() }
            }
        } message: {
            Text(NSLocalizedString("This will clear your listening time, streaks, and monthly progress. Your books, goals, and earned Milestones remain.", comment: "Reset stats confirm message"))
        }
    }

    private func settingsColumn(maxWidth: CGFloat? = nil, @ViewBuilder _ sections: () -> some View) -> some View {
        ScrollView {
            // Lazy: a dozen switches and as many menus, most of them below the screen, held up its
            // first display.
            LazyVStack(spacing: 22) { sections() }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
                .frame(maxWidth: maxWidth)
                .frame(maxWidth: .infinity)
        }
    }
}

#Preview("Settings") {
    SettingsView()
}
