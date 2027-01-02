import LibraryModels
import SwiftUI

struct SettingsView: View {
    // State is internal (not private) so the section extensions in
    // SettingsView+Sections.swift can drive it.
    let themeManager = ThemeManager.shared
    let statistics = ReadingStatistics.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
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
    @State var showingRecap = false
    @AppStorage(RecapPlan.daysKey) var recapDays = RecapPlan.defaultDays
    @State var showingWhatsNew = false
    @AppStorage(SwiftDataController.iCloudSyncKey) var iCloudSync = true
    /// Whole library folder, shown beside the Storage row. Recomputed each time Settings opens.
    @State var storageBytes: Int64?
    @State var diagnosticReports: [URL] = []
    @AppStorage(OnboardingView.completedKey) var onboardingCompleted = false
    @AppStorage(AppTips.resetPendingKey) var tipsResetPending = false

    /// The Mac's Settings window: its categories are tabs across the top.
    var isWindow = false
    /// Past its first display, the screen has what is further down too.
    @State private var isShown = false
    /// What a wide window's right column shows.
    @State private var category = SettingsCategory.appearance

    var body: some View {
        NavigationStack {
            layout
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
            .sheet(isPresented: $showingRecap) { RecapSettingsView() }
            .sheet(isPresented: $showingWhatsNew) { WhatsNewView() }
            .task {
                isShown = true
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

    @ViewBuilder
    private var layout: some View {
        if isWindow {
            VStack(spacing: 0) {
                SettingsTabStrip(selection: $category)
                Divider()
                settingsColumn { sections(of: category) }
                    .id(category)
                    .padding(.top, 18)
            }
            .toolbar(.hidden, for: .navigationBar)
        } else {
            // Both sides of iPhone Duo's fold, and a wide window: the categories on the left.
            FoldSplit {
                categories.padding(.horizontal, 12)
            } secondary: {
                chosenCategory
            } fallback: {
                WideColumns(leading: 260) { _ in
                    // The names line up with the title of the other screens, not the shape under one.
                    categories.padding(.leading, -14)
                } secondary: {
                    chosenCategory
                } narrow: {
                    settingsColumn(maxWidth: 640) {
                        appearanceSections
                        // A dozen switches and as many menus, all below the screen, held up its first display.
                        if isShown {
                            listeningSections
                            LibrarianSettingsSection()
                            connectionSections
                            aboutSections
                        }
                    }
                }
            }
        }
    }

    private var categories: some View {
        SettingsCategoryList(selection: $category)
            // The column has the title.
            .navigationBarTitleDisplayMode(.inline)
            .hidesNavigationBar()
    }

    private var chosenCategory: some View {
        settingsColumn(maxWidth: 592, alignment: .leading) {
            Text(category.title)
                .scaledFont(20, weight: .bold)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 6)
                .padding(.top, 28)
            sections(of: category)
        }
        // Another category starts from its top.
        .id(category)
    }

    @ViewBuilder
    private func sections(of category: SettingsCategory) -> some View {
        switch category {
        case .appearance: appearanceSections
        case .listening: listeningSections
        case .librarian: LibrarianSettingsSection()
        case .connections: connectionSections
        case .about: aboutSections
        }
    }

    @ViewBuilder var appearanceSections: some View {
        appearanceSection
        iconSection
        librarySection
    }

    @ViewBuilder var listeningSections: some View {
        playbackSections
        goalsSection
        WatchSettingsSection()
    }

    @ViewBuilder var connectionSections: some View {
        integrationsSection
        iCloudSection
    }

    @ViewBuilder var aboutSections: some View {
        dataSection
        // TipJarSection() // Hidden until the products exist in App Store Connect.
        aboutSection
    }

    private func settingsColumn(
        maxWidth: CGFloat? = nil, alignment: Alignment = .center, @ViewBuilder _ sections: () -> some View
    ) -> some View {
        ScrollView {
            // Not a `LazyVStack`: on iOS 26 it lays itself out without end once a section gets shorter.
            VStack(spacing: 22) { sections() }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
                .frame(maxWidth: maxWidth)
                .frame(maxWidth: .infinity, alignment: alignment)
        }
    }
}

#Preview("Settings") {
    SettingsView()
}
