import SwiftUI

// MARK: - Settings sections
//
// Each section is one glass card of hairline-separated rows. Pickers keep the `.menu` style:
// its value reads as the design's tinted "Système ⌄" on the right of the row.
extension SettingsView {
    var appearanceSection: some View {
        SettingsSection(title: NSLocalizedString("Appearance", comment: "Settings section: Appearance")) {
            SettingsPicker(
                title: NSLocalizedString("Theme", comment: "Theme setting label"),
                selection: $themeManager.currentTheme
            ) {
                ForEach(AppTheme.allCases, id: \.rawValue) { theme in
                    Text(theme.displayName).tag(theme)
                }
            }
            .onChange(of: themeManager.currentTheme) { _, newTheme in
                themeManager.setTheme(newTheme)
            }

            SettingsDivider()

            SettingsRow(title: NSLocalizedString("Accent Color", comment: "Accent color setting label")) {
                AccentColorMenu()
            }

            // iOS remembers the alternate icon itself, so the picker reads it back rather than
            // storing a copy. An iPad app on the Mac cannot swap its icon at all, so no row there.
            if UIApplication.shared.supportsAlternateIcons {
                SettingsDivider()

                SettingsPicker(
                    title: NSLocalizedString("App Icon", comment: "App icon setting label"),
                    selection: $appIcon
                ) {
                    Text(NSLocalizedString("Day", comment: "Light app icon")).tag("Day")
                    Text(NSLocalizedString("Night", comment: "Dark app icon")).tag("Night")
                }
                .onChange(of: appIcon) { _, icon in
                    UIApplication.shared.setAlternateIconName(icon == "Day" ? nil : icon)
                }
            }

            SettingsDivider()

            SettingsPicker(
                title: NSLocalizedString("Grid density", comment: "Grid density menu title"),
                selection: $gridColumns
            ) {
                ForEach(LibraryView.gridDensityChoices, id: \.self) { count in
                    Text(LibraryView.gridDensityName(count)).tag(count)
                }
            }
        }
    }

    var librarySection: some View {
        SettingsSection(title: NSLocalizedString("Library", comment: "Library navigation title")) {
            // On by default: a Hardcover series becomes a collection as soon as a volume is linked.
            // Off, the library asks once per series instead.
            SettingsToggle(
                title: NSLocalizedString("Group series into collections", comment: "Automatic series collections toggle"),
                isOn: $autoSeriesCollections
            )
            .onChange(of: autoSeriesCollections) { _, _ in AudiobookManager.shared.reconcileSeriesCollections() }

            SettingsDivider()

            SettingsToggle(
                title: NSLocalizedString("Show series books you don't own", comment: "Toggle for catalogue volumes in series cards"),
                isOn: $showMissingSeriesBooks
            )
        }
    }

    var playbackSection: some View {
        SettingsSection(title: NSLocalizedString("Playback", comment: "Settings section: Playback")) {
            skipIntervalRow(
                title: NSLocalizedString("Skip Backward", comment: "Skip backward accessibility label"),
                selection: Binding(
                    get: { themeManager.skipBackInterval },
                    set: { themeManager.setSkipBackInterval($0) }
                )
            )

            SettingsDivider()

            skipIntervalRow(
                title: NSLocalizedString("Skip Forward", comment: "Skip forward accessibility label"),
                selection: Binding(
                    get: { themeManager.skipForwardInterval },
                    set: { themeManager.setSkipForwardInterval($0) }
                )
            )

            SettingsDivider()

            SettingsPicker(
                title: NSLocalizedString("Car and headphone buttons", comment: "Setting: what the next and previous buttons of a car or headphones do"),
                selection: $trackButtons
            ) {
                Text(NSLocalizedString("Seconds", comment: "Car and headphone buttons: they skip by the chosen number of seconds")).tag(TrackButtons.seconds)
                Text(NSLocalizedString("Chapter", comment: "Car and headphone buttons: they change chapter")).tag(TrackButtons.chapter)
            }

            SettingsDivider()

            SettingsPicker(
                title: NSLocalizedString("Book opening delay", comment: "Full player playback delay setting"),
                selection: $bookOpeningDelayMS
            ) {
                Text("Off").tag(0)
                Text(verbatim: "100 ms").tag(100)
                Text(verbatim: "200 ms").tag(200)
                Text(verbatim: "500 ms").tag(500)
            }
            .accessibilityHint(Text("Delay playback when opening the full player. Miniplayer controls start immediately."))

            SettingsDivider()

            // On by default: resuming mid-word is the thing everyone notices, and the rewind
            // after a short pause is small enough to go unremarked.
            SettingsToggle(
                title: NSLocalizedString("Smart Rewind", comment: "Smart rewind toggle"),
                isOn: Binding(
                    get: { themeManager.smartRewindEnabled },
                    set: { themeManager.setSmartRewindEnabled($0) }
                )
            )

            SettingsDivider()

            // Off by default. On, every play starts the last timer the listener chose.
            SettingsToggle(
                title: NSLocalizedString("Auto Sleep Timer", comment: "Start the last used sleep timer on every play"),
                isOn: $autoSleepTimer
            )

            if !ProcessInfo.processInfo.isiOSAppOnMac {
                SettingsDivider()

                // On by default. Listens for the last half minute of a timer and just after.
                SettingsToggle(
                    title: NSLocalizedString("Shake to Restart Sleep Timer", comment: "Setting: a shake as the timer runs out starts it again"),
                    isOn: $shakeRestartsSleepTimer
                )
            }

            SettingsDivider()

            // Off by default: the file, its progress and its bookmarks go the moment the book ends.
            SettingsToggle(
                title: NSLocalizedString("Delete book when finished", comment: "Delete on completion toggle"),
                isOn: $deleteOnCompletion
            )

            SettingsDivider()

            SettingsToggle(
                title: NSLocalizedString("Chapter Times", comment: "Player chapter time line toggle"),
                isOn: $showChapterTimes
            )

            progressBarRows
            creditsRows
            globalSpeedRows
        }
    }

    @ViewBuilder private var progressBarRows: some View {
        SettingsDivider()

        // The same choice as tapping the times in the player; the lock screen bar follows it.
        SettingsPicker(
            title: NSLocalizedString("Progress bar spans", comment: "Player: what the scrubber covers"),
            selection: $scrubsBook
        ) {
            Text(NSLocalizedString("The chapter", comment: "Player: scrubber spans the chapter")).tag(false)
            Text(NSLocalizedString("The book", comment: "Player: scrubber spans the book")).tag(true)
        }
        .onChange(of: scrubsBook) { GlobalAudioManager.shared.updateNowPlayingInfo() }

        SettingsDivider()

        // On by default. Off keeps a brushed lock screen bar from moving the book.
        SettingsToggle(
            title: NSLocalizedString("Seek From Lock Screen", comment: "Lock screen progress bar seek toggle"),
            isOn: $remoteScrubbing
        )
        .onChange(of: remoteScrubbing) { GlobalAudioManager.shared.applyRemoteScrubbing() }
    }

    @ViewBuilder private var creditsRows: some View {
        SettingsDivider()

        // What playback does with opening and closing credits. The button by default: a
        // skip the listener did not ask for can cost them a piece of the story.
        SettingsPicker(
            title: NSLocalizedString("Credits", comment: "Settings: what playback does with opening and closing credits"),
            selection: $creditsMode
        ) {
            Text(NSLocalizedString("Play them", comment: "Credits setting: play credits like the rest")).tag(CreditsSkipMode.off)
            Text(NSLocalizedString("Show Skip button", comment: "Credits setting: offer a Skip button while credits play"))
                .tag(CreditsSkipMode.button)
            Text(NSLocalizedString("Skip automatically", comment: "Credits setting: skip credits without asking"))
                .tag(CreditsSkipMode.automatic)
        }

        if creditsMode != .off {
            SettingsDivider()

            // On: an audiobook is listened through for its credits when it is imported or
            // first played, on this device. Off: only the chapters the listener marks.
            SettingsToggle(
                title: NSLocalizedString("Detect credits", comment: "Find an audiobook's opening and closing credits"),
                isOn: $detectsCredits
            )
        }
    }

    @ViewBuilder private var globalSpeedRows: some View {
        SettingsDivider()

        // Off by default: a speed picked for one narrator rarely suits the next one.
        SettingsToggle(
            title: NSLocalizedString("Same Speed For All Books", comment: "Global playback speed toggle"),
            isOn: Binding(
                get: { themeManager.globalSpeedEnabled },
                set: { themeManager.setGlobalSpeedEnabled($0) }
            )
        )

        SettingsDivider()

        SettingsToggle(
            title: NSLocalizedString("Shorten Silences", comment: "Plays the pauses in a narration faster"),
            subtitle: NSLocalizedString(
                "Long pauses in the narration play faster. Works with audiobooks on this device.",
                comment: "Settings: explains Shorten Silences"
            ),
            isOn: $shortensPauses
        )

        if themeManager.globalSpeedEnabled {
            SettingsDivider()

            SettingsPicker(
                title: NSLocalizedString("Speed", comment: "Playback speed picker label"),
                selection: Binding(
                    get: { themeManager.globalSpeed },
                    set: { themeManager.setGlobalSpeed($0) }
                )
            ) {
                ForEach(PlaybackSpeed.choices(including: themeManager.globalSpeed), id: \.self) { speed in
                    Text(PlaybackSpeed.displayName(speed)).tag(speed)
                }
            }
        }
    }

    private func skipIntervalRow(title: String, selection: Binding<SkipInterval>) -> some View {
        SettingsPicker(title: title, selection: selection) {
            ForEach(SkipInterval.allCases, id: \.rawValue) { interval in
                Text(interval.displayName).tag(interval)
            }
        }
    }

    var goalsSection: some View {
        SettingsSection(title: NSLocalizedString("Reading Goals", comment: "Settings section: Reading Goals")) {
            Button {
                withHapticFeedback {
                    tempGoal = statistics.monthlyGoal / 3600
                    showingGoalEditor = true
                }
            } label: {
                SettingsRow(title: NSLocalizedString("Monthly Goal", comment: "Monthly goal setting label")) {
                    SettingsValue(text: statistics.formattedMonthlyGoal)
                }
            }
            .buttonStyle(.plain)
        }
    }

    var integrationsSection: some View {
        SettingsSection(title: NSLocalizedString("Integrations", comment: "Settings section: Integrations")) {
            NavigationLink {
                HardcoverSettingsView()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "books.vertical")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.tint)
                        .frame(width: 28, height: 28)
                        .background(Color.accentColor.opacity(0.18), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Hardcover").scaledFont(15)
                        HardcoverStatusLine()
                    }

                    Spacer(minLength: 8)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 15)
            }
            .buttonStyle(.plain)
            .simultaneousGesture(TapGesture().onEnded { withHapticFeedback {} })

            SettingsDivider()

            NavigationLink {
                AudiobookShelfSettingsView()
            } label: {
                SettingsRow(title: "AudiobookShelf", icon: "server.rack") {
                    SettingsValue(text: AudiobookShelfService.shared.isSignedIn
                        ? NSLocalizedString("Connected", comment: "AudiobookShelf status: signed in")
                        : NSLocalizedString("Not connected", comment: "AudiobookShelf status: signed out"))
                }
            }
            .buttonStyle(.plain)
            .simultaneousGesture(TapGesture().onEnded { withHapticFeedback {} })
        }
    }

    var dataSection: some View {
        SettingsSection(title: NSLocalizedString("Data", comment: "Settings section: Data management")) {
            SettingsToggle(
                title: NSLocalizedString("iCloud Sync", comment: "iCloud sync toggle"),
                isOn: $iCloudSync
            )
            Text(NSLocalizedString(
                "Progress, bookmarks and book details sync through iCloud. Audio stays on each device. Takes effect the next time the app starts.",
                comment: "iCloud sync explanation"
            ))
            .scaledFont(11.5)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.bottom, 14)
            .padding(.top, -8)

            SettingsDivider()

            Button {
                withHapticFeedback { showingStorage = true }
            } label: {
                SettingsRow(title: NSLocalizedString("Storage", comment: "Storage view title")) {
                    SettingsValue(text: storageBytes?.formatted(.byteCount(style: .file)) ?? "")
                }
            }
            .buttonStyle(.plain)

            SettingsDivider()

            Button {
                withHapticFeedback { showingBackupRestore = true }
            } label: {
                SettingsRow(title: NSLocalizedString("Restore Backup", comment: "Restore backup button label")) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .buttonStyle(.plain)

            SettingsDivider()

            Button {
                withHapticFeedback { showResetStatsConfirm = true }
            } label: {
                SettingsRow(
                    title: NSLocalizedString("Reset Listening Stats", comment: "Reset stats button label"),
                    titleColor: .red
                )
            }
            .buttonStyle(.plain)
        }
    }

    var aboutSection: some View {
        SettingsSection(title: NSLocalizedString("About", comment: "Settings section: About")) {
            SettingsRow(title: NSLocalizedString("Version", comment: "App version label")) {
                Text(Bundle.main.shortVersionString)
                    .scaledFont(15)
                    .foregroundStyle(.secondary)
            }

            SettingsDivider()

            Button { withHapticFeedback { onboardingCompleted = false } } label: {
                SettingsRow(title: NSLocalizedString("Show Welcome Screen", comment: "Settings: replay the onboarding"))
            }
            .buttonStyle(.plain)

            SettingsDivider()

            Button { withHapticFeedback { tipsResetPending = true } } label: {
                SettingsRow(title: NSLocalizedString("Reset Tips", comment: "Settings: show every in-app tip again")) {
                    if tipsResetPending {
                        Text(NSLocalizedString("On next launch", comment: "Settings: tips reset is pending"))
                            .scaledFont(13)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .buttonStyle(.plain)
            .disabled(tipsResetPending)

            // Only once iOS has delivered some, which takes a day of use.
            if !diagnosticReports.isEmpty {
                SettingsDivider()

                ShareLink(items: diagnosticReports) {
                    SettingsRow(title: NSLocalizedString("Share Diagnostics", comment: "Settings: share the crash and performance reports kept on this device")) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }
}
