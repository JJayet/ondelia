import SwiftUI

/// One of the player's two skips: a tap moves, a touch and hold changes by how much.
struct SkipButton<Label: View>: View {
    enum Direction { case backward, forward }

    let direction: Direction
    /// Draws the button around the symbol it is given, which says how far it goes.
    let label: @MainActor (_ systemImage: String) -> Label

    private let themeManager = ThemeManager.shared
    private let audioManager = GlobalAudioManager.shared

    init(_ direction: Direction, label: @escaping @MainActor (_ systemImage: String) -> Label) {
        self.direction = direction
        self.label = label
    }

    var body: some View {
        Menu {
            Picker(title, selection: Binding(get: { interval }, set: { change(to: $0) })) {
                ForEach(SkipInterval.allCases, id: \.self) { Text($0.spelledOut).tag($0) }
            }
        } label: {
            label("\(symbol).\(interval.rawValue)")
        } primaryAction: {
            withHapticFeedback(.light, skip)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .accessibilityLabel(title)
        .accessibilityHint(NSLocalizedString("Touch and hold to change the length.", comment: "Skip buttons: accessibility hint"))
        .accessibilityIdentifier(identifier)
    }

    private var interval: SkipInterval {
        direction == .backward ? themeManager.skipBackInterval : themeManager.skipForwardInterval
    }

    private var symbol: String { direction == .backward ? "gobackward" : "goforward" }

    private var title: String {
        direction == .backward
            ? NSLocalizedString("Skip Backward", comment: "Skip backward accessibility label")
            : NSLocalizedString("Skip Forward", comment: "Skip forward accessibility label")
    }

    private var identifier: String {
        direction == .backward
            ? AccessibilityIdentifiers.Player.skipBackwardButton
            : AccessibilityIdentifiers.Player.skipForwardButton
    }

    private func skip() {
        switch direction {
        case .backward: audioManager.skipBackward(interval.seconds)
        case .forward: audioManager.skipForward(interval.seconds)
        }
    }

    private func change(to interval: SkipInterval) {
        switch direction {
        case .backward: themeManager.setSkipBackInterval(interval)
        case .forward: themeManager.setSkipForwardInterval(interval)
        }
        // They know now.
        SkipLengthTip.isDue = false
    }
}

extension SkipInterval {
    /// "15 seconds", in the listener's language.
    var spelledOut: String {
        Duration.seconds(rawValue).formatted(.units(allowed: [.seconds], width: .wide))
    }
}

/// Pointed at the skip back button the first time a new listener opens the player. Not one of
/// `AppTips`: those wait for a few uses and come one a day, and this one belongs to that moment.
enum SkipLengthTip {
    static let dueKey = "tips.skipLengthDue"

    static var isDue: Bool {
        get { UserDefaults.standard.bool(forKey: dueKey) }
        set { UserDefaults.standard.set(newValue, forKey: dueKey) }
    }
}

extension View {
    /// The tip over this button, for as long as it is due.
    func skipLengthTip() -> some View { modifier(SkipLengthTipModifier()) }
}

private struct SkipLengthTipModifier: ViewModifier {
    @AppStorage(SkipLengthTip.dueKey) private var isDue = false
    /// The player settles before it appears.
    @State private var isReady = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                ZStack {
                    if isDue, isReady {
                        SkipLengthBubble { withAnimation { isDue = false } }
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .scale(scale: 0.94, anchor: .bottomLeading).combined(with: .opacity)
                            )
                    }
                }
                // Its bottom on the button's top, its arrow over the button's middle.
                .alignmentGuide(.top) { $0[.bottom] - 6 }
                .alignmentGuide(HorizontalAlignment.center) { _ in SkipLengthBubble.arrowMiddle }
            }
            // Over the play button beside it.
            .zIndex(1)
            .task {
                guard isDue else { return }
                try? await Task.sleep(for: .milliseconds(900))
                withAnimation(.spring(duration: 0.35)) { isReady = true }
            }
    }
}

private struct SkipLengthBubble: View {
    nonisolated static let arrowMiddle: CGFloat = 60

    let onDismiss: () -> Void
    private let interval = ThemeManager.shared.skipBackInterval

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(String(
                format: NSLocalizedString("Is %@ too short?", comment: "Tip title: skip length. %@ is “15 seconds”"),
                interval.spelledOut
            ))
            .scaledFont(15, weight: .bold)
            Text(NSLocalizedString("Touch and hold the button to change the length.", comment: "Tip message: skip length"))
                .scaledFont(14.5)
                .opacity(0.8)
            Button {
                withHapticFeedback { onDismiss() }
            } label: {
                Text(NSLocalizedString("Got It", comment: "Dismiss the skip length tip"))
                    .scaledFont(14.5, weight: .bold)
                    .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(Color(uiColor: .systemBackground))
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 14)
        .padding(.bottom, 4)
        .padding(.horizontal, 16)
        .frame(width: 262, alignment: .leading)
        .background(Color.primary, in: .rect(cornerRadius: 18))
        .overlay(alignment: .bottomLeading) {
            Arrow()
                .fill(Color.primary)
                .frame(width: 20, height: 9)
                .offset(x: Self.arrowMiddle - 10, y: 8.5)
        }
        .shadow(color: .black.opacity(0.25), radius: 14, y: 6)
        .accessibilityElement(children: .contain)
    }

    private struct Arrow: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.minX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
                path.closeSubpath()
            }
        }
    }
}
