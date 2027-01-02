import SwiftUI

// MARK: - Settings sections
//
// Each section is one card of hairline-separated rows. Pickers keep the `.menu` style:
// its value reads as the design's tinted "Système ⌄" on the right of the row.
extension SettingsView {
    var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(NSLocalizedString("Appearance", comment: "Settings section: Appearance"))
                .padding(.horizontal, 6)

            VStack(alignment: .leading, spacing: 14) {
                SegmentedChoice(
                    title: NSLocalizedString("Theme", comment: "Theme setting label"),
                    choices: AppTheme.allCases,
                    selection: themeManager.currentTheme,
                    name: { $0.displayName },
                    onSelect: themeManager.setTheme
                )

                AccentDots()

                VStack(alignment: .leading, spacing: 9) {
                    Text(NSLocalizedString("Book Background", comment: "Appearance setting: what the player and book pages are drawn on"))
                        .scaledFont(15, weight: .medium)
                        .padding(.horizontal, 4)
                        .accessibilityHidden(true)
                    SegmentedChoice(
                        title: NSLocalizedString("Book Background", comment: "Appearance setting: what the player and book pages are drawn on"),
                        choices: BookBackground.allCases,
                        selection: themeManager.bookBackground,
                        name: { $0.displayName },
                        onSelect: themeManager.setBookBackground
                    )
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 16)
            .card()
        }
    }

    // iOS remembers the alternate icon itself, so the row reads it back rather than storing a
    // copy.
    @ViewBuilder
    var iconSection: some View {
        if AppIcon.canChange {
            SettingsSection(title: NSLocalizedString("App Icon", comment: "App icon setting label")) {
                AppIconRow(selection: appIcon) { icon in
                    appIcon = icon
                    icon.apply()
                }
                .padding(.vertical, 16)
                .clipShape(.rect(cornerRadius: 26))
            }
        }
    }

    var librarySection: some View {
        SettingsSection(title: NSLocalizedString("Library", comment: "Library navigation title")) {
            // On by default: a Hardcover series becomes a collection as soon as a volume is linked.
            // Off, the library asks once per series instead.
            SettingsToggle(
                title: NSLocalizedString("Group Series into Collections", comment: "Automatic series collections toggle"),
                isOn: $autoSeriesCollections
            )
            .onChange(of: autoSeriesCollections) { _, _ in AudiobookManager.shared.reconcileSeriesCollections() }

            SettingsDivider()

            SettingsToggle(
                title: NSLocalizedString("Show Series Books You Don't Own", comment: "Toggle for catalogue volumes in series cards"),
                isOn: $showMissingSeriesBooks
            )

            SettingsDivider()

            SettingsToggle(
                title: AboutTheBookSection.title,
                subtitle: ChatGPTAccount.shared.answers(for: .librarian)
                    ? NSLocalizedString(
                        "Tidbits from Wikipedia and your ChatGPT on each book’s page.",
                        comment: "Settings: explains About the Book, when ChatGPT is connected"
                    )
                    : NSLocalizedString(
                        "Tidbits from Wikipedia on each book’s page, picked and reworded by AI.",
                        comment: "Settings: explains About the Book"
                    ),
                isOn: Binding(get: { BookTidbits.shared.isOn == true }, set: { BookTidbits.shared.setOn($0) })
            )
            .accessibilityIdentifier(AccessibilityIdentifiers.Tidbits.settingsToggle)

            SettingsDivider()

            SettingsPicker(
                title: NSLocalizedString("Grid Density", comment: "Grid density menu title"),
                selection: $gridColumns,
                choices: Array(LibraryView.gridDensityChoices),
                name: { LibraryView.gridDensityName($0) }
            )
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
                    SettingsValue(text: statistics.formattedMonthlyGoal, chevron: false)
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
                    // As in `SettingsRow`.
                    if !dynamicTypeSize.isAccessibilitySize {
                        Image(systemName: "books.vertical")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.tint)
                            .frame(width: 28, height: 28)
                            .background(Color.chosenAccent.opacity(0.18), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .accessibilityHidden(true)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Hardcover").scaledFont(15)
                        HardcoverStatusLine()
                    }

                    Spacer(minLength: 8)

                    Image(systemName: "chevron.right")
                        .scaledSymbol(12, weight: .semibold)
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 15)
                .contentShape(Rectangle())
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

            SettingsDivider()
            ChatGPTAccountRow()
        }
    }

    var iCloudSection: some View {
        SettingsSection(title: "iCloud") {
            SettingsToggle(
                title: NSLocalizedString("iCloud Sync", comment: "iCloud sync toggle"),
                isOn: $iCloudSync
            )
            Text(NSLocalizedString(
                "Progress, bookmarks and book details sync through iCloud. Audio stays on each device. Takes effect the next time the app starts.",
                comment: "iCloud sync explanation"
            ))
            .scaledFont(11.5)
            .foregroundStyle(Color.quietText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.bottom, 14)
            .padding(.top, -8)
        }
    }

    var dataSection: some View {
        SettingsSection(title: NSLocalizedString("Data", comment: "Settings section: Data management")) {
            Button {
                withHapticFeedback { showingStorage = true }
            } label: {
                SettingsRow(title: NSLocalizedString("Storage", comment: "Storage view title")) {
                    SettingsValue(text: storageBytes?.formatted(.byteCount(style: .file)) ?? "", chevron: false)
                }
            }
            .buttonStyle(.plain)

            SettingsDivider()

            Button {
                withHapticFeedback { showingBackupRestore = true }
            } label: {
                SettingsRow(title: NSLocalizedString("Restore Backup", comment: "Restore backup button label"))
            }
            .buttonStyle(.plain)

            SettingsDivider()

            Button {
                withHapticFeedback { showResetStatsConfirm = true }
            } label: {
                SettingsRow(
                    title: NSLocalizedString("Reset Listening Stats", comment: "Reset stats button label"),
                    titleColor: .deleteRed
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
                    .foregroundStyle(Color.quietText)
            }

            SettingsDivider()

            Button { withHapticFeedback { showingWhatsNew = true } } label: {
                SettingsRow(title: NSLocalizedString("What’s New", comment: "Settings: show the highlights of the last update"))
            }
            .buttonStyle(.plain)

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
                            .foregroundStyle(Color.quietText)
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
                            .scaledSymbol(13, weight: .semibold)
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }
}
