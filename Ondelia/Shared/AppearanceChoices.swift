import SwiftUI

// What Settings and the first launch both choose the app's look with.

/// A row of segments, the chosen one filled with the listener's colour. The system's control
/// cannot be filled, and is too low for a finger. Where its words no longer fit side by side, a menu.
struct SegmentedChoice<Value: Hashable>: View {
    let title: String
    let choices: [Value]
    let selection: Value
    let name: @MainActor (Value) -> String
    let onSelect: @MainActor (Value) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize { menu } else { segments }
    }

    private var menu: some View {
        Menu {
            Picker(title, selection: Binding(get: { selection }, set: { choice in withHapticFeedback { onSelect(choice) } })) {
                ForEach(choices, id: \.self) { Text(name($0)).tag($0) }
            }
        } label: {
            HStack(spacing: 8) {
                Text(name(selection))
                    .scaledFont(14.5, weight: .semibold)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.up.chevron.down").scaledSymbol(12, weight: .medium)
            }
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .frame(minHeight: 52)
            .background(Color.quietFill, in: .rect(cornerRadius: 24))
            .contentShape(.rect)
        }
        .accessibilityLabel(title)
        .accessibilityValue(name(selection))
    }

    private var segments: some View {
        HStack(spacing: 4) {
            ForEach(choices, id: \.self) { choice in
                let isSelected = choice == selection
                Button {
                    withHapticFeedback { onSelect(choice) }
                } label: {
                    Text(name(choice))
                        .scaledFont(14.5, weight: .semibold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(isSelected ? AnyShapeStyle(Color.onAccent) : AnyShapeStyle(.primary))
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 20))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Color.quietFill, in: .rect(cornerRadius: 24))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

/// The eight colours side by side, a ring around the listener's.
struct AccentDots: View {
    /// They appear one after the other.
    var popsIn = false

    private let themeManager = ThemeManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(AccentColor.allCases.enumerated()), id: \.element) { index, color in
                let isSelected = color == themeManager.accentColor
                Button {
                    withHapticFeedback {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.4)) { themeManager.setAccentColor(color) }
                    }
                } label: {
                    Circle()
                        .fill(color.swatch)
                        .padding(5)
                        .overlay { if isSelected { Circle().strokeBorder(.primary, lineWidth: 2.5) } }
                        .frame(width: 34, height: 34)
                        .frame(maxWidth: 64, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .modifier(PopsIn(delay: popsIn ? 0.24 + Double(index) * 0.045 : nil))
                .frame(maxWidth: .infinity)
                .accessibilityLabel(color.displayName)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(NSLocalizedString("Accent Color", comment: "Accent color setting label"))
    }
}

/// The seven icons in a row that scrolls, each shown as it looks on the Home Screen.
struct AppIconRow: View {
    let selection: AppIcon
    var side: CGFloat = 72
    let onSelect: @MainActor (AppIcon) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 16) {
                ForEach(AppIcon.allCases, id: \.self) { icon in
                    let isSelected = icon == selection
                    Button {
                        withHapticFeedback { onSelect(icon) }
                    } label: {
                        VStack(spacing: 9) {
                            Image(decorative: icon.preview)
                                .resizable()
                                .frame(width: side, height: side)
                                .clipShape(.rect(cornerRadius: side * 0.236))
                                .padding(5.5)
                                .overlay {
                                    if isSelected {
                                        RoundedRectangle(cornerRadius: side * 0.236 + 5.5, style: .continuous)
                                            .strokeBorder(.tint, lineWidth: 2.5)
                                    }
                                }
                            Text(icon.displayName)
                                .scaledFont(14, weight: isSelected ? .bold : .regular)
                                .foregroundStyle(isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(Color.quietText))
                                .lineLimit(1)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.leading, 15)
            .padding(.trailing, 20)
        }
        .scrollIndicators(.hidden)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(NSLocalizedString("App Icon", comment: "App icon setting label"))
    }
}
