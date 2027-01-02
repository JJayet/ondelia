import SwiftUI

/// One grouped card of settings rows. The design draws each section as a single glass panel
/// with hairline-separated rows inside, which an inset-grouped `List` cannot.
struct SettingsCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .card()
    }
}

/// The hairline between two rows, inset past the row's leading padding.
struct SettingsDivider: View {
    var body: some View {
        Rectangle()
            .fill(.quaternary)
            .frame(height: 0.5)
            .padding(.leading, 18)
    }
}

/// A settings row: title on the left, whatever the row is controlled by on the right.
struct SettingsRow<Trailing: View>: View {
    let title: String
    /// Optional leading tile — the design only gives one to integrations.
    var icon: String?
    var iconTint: Color?
    var titleColor: Color = .primary
    @ViewBuilder let trailing: Trailing
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: 12) {
            // The largest text needs the whole width, or the title breaks in the middle of a word.
            if let icon, !dynamicTypeSize.isAccessibilitySize {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(iconTint ?? .chosenAccent)
                    .frame(width: 28, height: 28)
                    .background((iconTint ?? .chosenAccent).opacity(0.18), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityHidden(true)
            }

            // Large text gets the value under the title, as in `SettingsPicker`.
            RowOrColumn(spacing: 8, columnSpacing: 4, from: .xxLarge) {
                Text(title)
                    .scaledFont(15)
                    .foregroundStyle(titleColor)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                trailing
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 15)
        // Without it a plain button only answers on what is drawn, not between title and value.
        .contentShape(Rectangle())
    }
}

extension SettingsRow where Trailing == EmptyView {
    init(title: String, icon: String? = nil, iconTint: Color? = nil, titleColor: Color = .primary) {
        self.init(title: title, icon: icon, iconTint: iconTint, titleColor: titleColor) { EmptyView() }
    }
}

/// A row that is a switch. One element for VoiceOver, named by the row's title.
struct SettingsToggle: View {
    let title: String
    var subtitle: String?
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).scaledFont(15)
                if let subtitle {
                    Text(subtitle)
                        .scaledFont(12)
                        .foregroundStyle(Color.quietText)
                }
            }
        }
        .toggleStyle(StackingSwitch())
        .padding(.horizontal, 18)
        .padding(.vertical, 15)
    }
}

/// A switch that goes under its title at the accessibility sizes: beside it, the title would break mid-word.
private struct StackingSwitch: ToggleStyle {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func makeBody(configuration: Configuration) -> some View {
        let toggle = Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                // The switch says it itself.
                configuration.label.accessibilityHidden(true)
                toggle.labelsHidden()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            toggle
        }
    }
}

/// A row that is a choice, made in a menu.
///
/// The value is drawn here and not by `.pickerStyle(.menu)`: that one wrapped a long value onto
/// more lines than the row had room for, over the row below.
struct SettingsPicker<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let choices: [Value]
    let name: @MainActor (Value) -> String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Large text gets the value under the title: side by side, both would break mid-word.
    private var isStacked: Bool { dynamicTypeSize >= .xxLarge }

    var body: some View {
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            Text(title)
                .scaledFont(15)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, isStacked ? 15 : 0)
                // The menu says the title itself.
                .accessibilityHidden(true)

            Menu {
                Picker(title, selection: $selection) {
                    ForEach(choices, id: \.self) { Text(name($0)).tag($0) }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(name(selection))
                        .scaledFont(15)
                        .foregroundStyle(Color.primary)
                        .multilineTextAlignment(isStacked ? .leading : .trailing)
                        .fixedSize(horizontal: false, vertical: true)
                    Image(systemName: "chevron.up.chevron.down")
                        .scaledSymbol(12, weight: .medium)
                }
                // As tall as a switch, and the whole height of the row to touch.
                .frame(minHeight: 28)
                .padding(.vertical, 15)
                .contentShape(Rectangle())
            }
            // The value keeps to one line where it can; the title wraps first.
            .layoutPriority(1)
            .accessibilityLabel(title)
            .accessibilityValue(name(selection))
        }
        .padding(.horizontal, 18)
    }
}

/// The right-hand value of a row that opens something rather than holding a control. The chevron is for a page that
/// slides in: a sheet, an alert or a menu comes without.
struct SettingsValue: View {
    let text: String
    var chevron = true

    var body: some View {
        HStack(spacing: 6) {
            Text(text)
                .scaledFont(15)
                .foregroundStyle(Color.quietText)
            if chevron {
                Image(systemName: "chevron.right")
                    .scaledSymbol(12, weight: .semibold)
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// What the Hardcover integration is currently doing, under its row: green check and the last
/// sync when it is linked, an invitation when it is not.
struct HardcoverStatusLine: View {
    private let service = HardcoverService.shared
    @AppStorage(HardcoverService.Defaults.needsSignIn) private var needsSignIn = false

    var body: some View {
        HStack(spacing: 5) {
            if needsSignIn {
                Image(systemName: "exclamationmark.circle")
                    .scaledSymbol(11)
                    .foregroundStyle(Color.hardcoverAmber)
                    .accessibilityHidden(true)
            } else if service.isLinked {
                Image(systemName: "checkmark.circle.fill")
                    .scaledSymbol(11)
                    .foregroundStyle(Color.okGreen)
                    .accessibilityHidden(true)
            }
            Text(text)
                .scaledFont(11.5)
                .foregroundStyle(needsSignIn ? Color.hardcoverAmber : Color.quietText)
                .multilineTextAlignment(.leading)
                .wrapsWhenLarge(2)
        }
    }

    private var text: String {
        guard !needsSignIn else {
            return NSLocalizedString("Sign in again", comment: "AudiobookShelf: the server asks for a new sign-in")
        }
        guard service.isLinked else {
            return NSLocalizedString("Not connected", comment: "Hardcover status: no token")
        }
        guard let date = service.lastSyncedAt else {
            return NSLocalizedString("Connected", comment: "Hardcover status: linked, never synced")
        }
        return String(
            format: NSLocalizedString("Synced %@", comment: "Hardcover status: relative last sync"),
            date.formatted(.relative(presentation: .named))
        )
    }
}

/// Section label + its card, so every section is written the same way.
struct SettingsSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(title).padding(.horizontal, 8)
            SettingsCard { content }
        }
    }
}
