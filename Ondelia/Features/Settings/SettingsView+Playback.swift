import SwiftUI

// MARK: - Settings: playback
//
// Everything about listening, in small groups: the group's title says what its rows are about, and
// a row whose name is not enough has a line under it.
extension SettingsView {
    @ViewBuilder var playbackSections: some View {
        navigationSection
        progressBarSection
        sleepTimerSection
        speedAndCreditsSection
        endOfBookSection
    }

    private var navigationSection: some View {
        SettingsSection(title: NSLocalizedString("Navigation", comment: "Settings section: moving around in an audiobook")) {
            skipIntervalRow(
                title: NSLocalizedString("Skip Back Button", comment: "Setting: how far the player's back button jumps"),
                selection: Binding(
                    get: { themeManager.skipBackInterval },
                    set: { themeManager.setSkipBackInterval($0) }
                )
            )

            SettingsDivider()

            skipIntervalRow(
                title: NSLocalizedString("Skip Forward Button", comment: "Setting: how far the player's forward button jumps"),
                selection: Binding(
                    get: { themeManager.skipForwardInterval },
                    set: { themeManager.setSkipForwardInterval($0) }
                )
            )

            SettingsDivider()

            SettingsPicker(
                title: NSLocalizedString("Bluetooth Behavior", comment: "Setting: what the next and previous buttons of a car or headphones do"),
                selection: $trackButtons,
                choices: [.seconds, .chapter],
                name: {
                    switch $0 {
                    case .seconds:
                        NSLocalizedString("Skip Back or Forward", comment: "Bluetooth Behavior: the buttons skip by the chosen number of seconds")
                    case .chapter:
                        NSLocalizedString("Change Chapter", comment: "Bluetooth Behavior: the buttons change chapter")
                    }
                }
            )

            SettingsDivider()

            // On by default: resuming mid-word is the thing everyone notices, and the rewind
            // after a short pause is small enough to go unremarked.
            SettingsToggle(
                title: NSLocalizedString("Step Back a Little on Play", comment: "Smart rewind toggle"),
                subtitle: NSLocalizedString("Up to 30 seconds, depending on how long you paused.", comment: "Settings: explains Step Back a Little on Play"),
                isOn: Binding(
                    get: { themeManager.smartRewindEnabled },
                    set: { themeManager.setSmartRewindEnabled($0) }
                )
            )

            SettingsDivider()

            Button {
                withHapticFeedback { showingRecap = true }
            } label: {
                SettingsRow(title: RecapSettingsView.title) {
                    SettingsValue(text: RecapSettingsView.name(of: recapDays), chevron: false)
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(AccessibilityIdentifiers.Recap.settingsRow)
        }
    }

    private var progressBarSection: some View {
        SettingsSection(title: NSLocalizedString("Progress Bar", comment: "Settings section: Progress Bar")) {
            // The lock screen bar follows it.
            SettingsPicker(
                title: NSLocalizedString("The Bar Shows", comment: "Setting: what the progress bar covers, the chapter or the book"),
                selection: $scrubsBook,
                choices: [false, true],
                name: {
                    $0
                        ? NSLocalizedString("The book", comment: "Player: scrubber spans the book")
                        : NSLocalizedString("The chapter", comment: "Player: scrubber spans the chapter")
                }
            )
            .onChange(of: scrubsBook) { GlobalAudioManager.shared.updateNowPlayingInfo() }

            SettingsDivider()

            // On by default. Off keeps a brushed lock screen bar from moving the book.
            SettingsToggle(
                title: NSLocalizedString("Move the Bar on the Lock Screen", comment: "Lock screen progress bar seek toggle"),
                subtitle: NSLocalizedString("Turn off to avoid accidental jumps.", comment: "Settings: explains Move the Bar on the Lock Screen"),
                isOn: $remoteScrubbing
            )
            .onChange(of: remoteScrubbing) { GlobalAudioManager.shared.applyRemoteScrubbing() }
        }
    }

    private var sleepTimerSection: some View {
        SettingsSection(title: NSLocalizedString("Sleep Timer", comment: "Sleep timer accessibility label")) {
            // Off by default. On, every play starts the last timer the listener chose.
            SettingsToggle(
                title: NSLocalizedString("Start on Every Play", comment: "Setting: every play starts the sleep timer"),
                subtitle: NSLocalizedString("Uses the last length you chose.", comment: "Settings: explains Start on Every Play"),
                isOn: $autoSleepTimer
            )

            if !Platform.isMac {
                SettingsDivider()

                // On by default. Listens for the last half minute of a timer and just after.
                SettingsToggle(
                    title: NSLocalizedString("Shake to Restart", comment: "Setting: a shake as the sleep timer runs out starts it again"),
                    subtitle: NSLocalizedString("In the last 30 seconds, or just after playback stops.", comment: "Settings: explains Shake to Restart"),
                    isOn: $shakeRestartsSleepTimer
                )
            }
        }
    }

    private var speedAndCreditsSection: some View {
        SettingsSection(title: NSLocalizedString("Speed and Credits", comment: "Settings section: Speed and Credits")) {
            // Off by default: a speed picked for one narrator rarely suits the next one.
            SettingsToggle(
                title: NSLocalizedString("Same Speed for All Books", comment: "Global playback speed toggle"),
                isOn: Binding(
                    get: { themeManager.globalSpeedEnabled },
                    set: { themeManager.setGlobalSpeedEnabled($0) }
                )
            )

            if themeManager.globalSpeedEnabled {
                SettingsDivider()

                SettingsPicker(
                    title: NSLocalizedString("Speed", comment: "Playback speed picker label"),
                    selection: Binding(
                        get: { themeManager.globalSpeed },
                        set: { themeManager.setGlobalSpeed($0) }
                    ),
                    choices: PlaybackSpeed.choices(including: themeManager.globalSpeed),
                    name: { PlaybackSpeed.displayName($0) }
                )
            }

            SettingsDivider()

            SettingsToggle(
                title: NSLocalizedString("Shorten Silences", comment: "Plays the pauses in a narration faster"),
                isOn: $shortensPauses
            )

            creditsRows
        }
    }

    @ViewBuilder private var creditsRows: some View {
        SettingsDivider()

        // On: an audiobook is listened through for its credits when it is imported or first played, on this
        // device. Off: they play like the rest.
        SettingsToggle(
            title: NSLocalizedString("Detect Credits", comment: "Find an audiobook's opening and closing credits"),
            isOn: Binding(
                get: { detectsCredits && creditsMode != .off },
                set: { isOn in
                    if isOn { detectsCredits = true }
                    if !isOn { creditsMode = .off } else if creditsMode == .off { creditsMode = .fallback }
                }
            )
        )

        if detectsCredits, creditsMode != .off {
            SettingsDivider()

            // The button by default: a skip the listener did not ask for can cost them a piece of the story.
            SettingsPicker(
                title: NSLocalizedString("Opening and Closing Credits", comment: "Settings: what playback does with opening and closing credits"),
                selection: $creditsMode,
                choices: [.button, .automatic],
                name: {
                    $0 == .automatic
                        ? NSLocalizedString("Skip Automatically", comment: "Credits setting: playback jumps over credits on its own")
                        : NSLocalizedString("Show Skip Button", comment: "Credits setting: offer a Skip button while credits play")
                }
            )

            SettingsDivider()

            ChatGPTPicker(
                title: NSLocalizedString("Who Detects Credits", comment: "Setting: this device, or the listener's ChatGPT"),
                use: .credits
            )
        }
    }

    private var endOfBookSection: some View {
        SettingsSection(title: NSLocalizedString("End of Book", comment: "Settings section: End of Book")) {
            // Off by default: the file, its progress and its bookmarks go the moment the book ends.
            SettingsToggle(
                title: NSLocalizedString("Delete Book When Finished", comment: "Delete on completion toggle"),
                subtitle: NSLocalizedString("Its progress and bookmarks go with it.", comment: "Settings: explains Delete Book When Finished"),
                isOn: $deleteOnCompletion
            )
        }
    }

    private func skipIntervalRow(title: String, selection: Binding<SkipInterval>) -> some View {
        SettingsPicker(
            title: title,
            selection: selection,
            choices: Array(SkipInterval.allCases),
            name: { $0.displayName }
        )
    }
}
