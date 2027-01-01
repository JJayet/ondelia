import SwiftUI

/// What Settings is about, in order. A phone shows them all on one page; a wide window lists them on
/// the left, and the Mac's Settings window has a tab for each.
enum SettingsCategory: String, CaseIterable, Identifiable {
    case appearance, listening, librarian, connections, about

    var id: Self { self }

    var title: String {
        switch self {
        case .appearance: NSLocalizedString("Appearance", comment: "Settings section: Appearance")
        case .listening: NSLocalizedString("Listening", comment: "Settings category: playback, goal and Apple Watch")
        case .librarian: NSLocalizedString("The Librarian", comment: "Who recommends books, in a conversation")
        case .connections: NSLocalizedString("Connections", comment: "Settings category: Hardcover, AudiobookShelf and iCloud")
        case .about: NSLocalizedString("About", comment: "Settings section: About")
        }
    }

    /// Nil for the Librarian, who has a mark of its own.
    var icon: String? {
        switch self {
        case .appearance: "paintpalette"
        case .listening: "speaker.wave.2"
        case .librarian: nil
        case .connections: "server.rack"
        case .about: "info.circle"
        }
    }

    var accessibilityID: String { AccessibilityIdentifiers.Settings.category + rawValue }
}

private struct SettingsCategoryIcon: View {
    let category: SettingsCategory

    var body: some View {
        if let icon = category.icon {
            Image(systemName: icon).scaledSymbol(18, weight: .medium).accessibilityHidden(true)
        } else {
            LibrarianOrb(size: 19)
        }
    }
}

/// The categories of a wide window, down its left column.
struct SettingsCategoryList: View {
    @Binding var selection: SettingsCategory
    @ScaledMetric(relativeTo: .title3) private var iconWidth: CGFloat = 26

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                Text(NSLocalizedString("Settings", comment: "Settings view title"))
                    .scaledFont(34, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 14)
                    .padding(.top, 18)
                    .padding(.bottom, 12)

                ForEach(SettingsCategory.allCases) { category in
                    Button {
                        withHapticFeedback { selection = category }
                    } label: {
                        HStack(spacing: 13) {
                            SettingsCategoryIcon(category: category)
                                .foregroundStyle(.tint)
                                .frame(width: min(iconWidth, 46))
                            Text(category.title)
                                .scaledFont(16, weight: .semibold)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 14)
                        .frame(minHeight: 54)
                        .background(
                            selection == category ? Color.primary.opacity(0.12) : .clear,
                            in: .rect(cornerRadius: 18, style: .continuous)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selection == category ? .isSelected : [])
                    .accessibilityIdentifier(category.accessibilityID)
                }

                Text(NSLocalizedString("Ondelia is free and open source.", comment: "Settings: under the list of categories"))
                    .scaledFont(14)
                    .foregroundStyle(Color.quietText)
                    .padding(.horizontal, 14)
                    .padding(.top, 16)
            }
            .padding(.bottom, 24)
        }
    }
}

/// The tabs across the top of the Mac's Settings window.
struct SettingsTabStrip: View {
    @Binding var selection: SettingsCategory

    var body: some View {
        HStack(spacing: 6) {
            ForEach(SettingsCategory.allCases) { category in
                Button {
                    selection = category
                } label: {
                    VStack(spacing: 5) {
                        SettingsCategoryIcon(category: category).frame(height: 22)
                        Text(category.title).scaledFont(12.5, weight: .semibold)
                    }
                    .foregroundStyle(selection == category ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                    .frame(minWidth: 96, minHeight: 58)
                    .background(
                        selection == category ? Color.primary.opacity(0.09) : .clear,
                        in: .rect(cornerRadius: 14, style: .continuous)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == category ? .isSelected : [])
                .accessibilityIdentifier(category.accessibilityID)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
    }
}
