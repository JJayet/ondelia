import SwiftUI

// The pieces every step of the first launch is made of.

/// Comes up into place, a moment after the step does.
private struct RisesIn: ViewModifier {
    let delay: Double
    @State private var isShown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(isShown || reduceMotion ? 1 : 0)
            .offset(y: isShown || reduceMotion ? 0 : 10)
            .onAppear {
                withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.6).delay(delay)) { isShown = true }
            }
    }
}

/// Grows a little past its size, then settles. There from the start when `delay` is nil.
struct PopsIn: ViewModifier {
    let delay: Double?
    @State private var isShown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let isShown = isShown || reduceMotion || delay == nil
        content
            .opacity(isShown ? 1 : 0)
            .scaleEffect(isShown ? 1 : 0.3)
            .onAppear {
                guard let delay else { return }
                withAnimation(.timingCurve(0.2, 1.5, 0.4, 1, duration: 0.45).delay(delay)) { self.isShown = true }
            }
    }
}

extension View {
    func risesIn(after delay: Double) -> some View { modifier(RisesIn(delay: delay)) }
}

struct OnboardingTitle: View {
    let text: String
    @AccessibilityFocusState private var isFocused: Bool

    var body: some View {
        Text(text)
            .scaledFont(32, weight: .bold)
            .tracking(-1)
            .foregroundStyle(Color.ink)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($isFocused)
            // One step replaces another without a word: VoiceOver goes on from its title, once it is up.
            .task {
                try? await Task.sleep(for: .milliseconds(900))
                if !Task.isCancelled { isFocused = true }
            }
    }
}

struct OnboardingBody: View {
    let text: String

    var body: some View {
        Text(text)
            .scaledFont(16.5)
            .lineSpacing(3)
            .foregroundStyle(Color.ink.opacity(0.88))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 10)
    }
}

/// The step's one button, across its whole width.
struct OnboardingButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button {
            withHapticFeedback(.medium) { action() }
        } label: {
            Text(title)
                .scaledFont(17, weight: .bold)
                .foregroundStyle(Color.onAccent)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(Color.chosenAccent, in: .rect(cornerRadius: 28))
                .contentShape(.rect(cornerRadius: 28))
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.defaultAction)
    }
}

/// The way out under it.
struct OnboardingLink: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button {
            withHapticFeedback { action() }
        } label: {
            Text(title)
                .scaledFont(16, weight: .semibold)
                .foregroundStyle(Color.ink)
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// On a Mac, where to let go of the books dragged from the Finder. The whole window takes them:
/// this says so, and a click chooses them instead.
struct OnboardingDropZone: View {
    /// Books are held over the window.
    let isTargeted: Bool
    let action: () -> Void

    var body: some View {
        Button {
            withHapticFeedback { action() }
        } label: {
            VStack(spacing: 9) {
                Image(systemName: "folder")
                    .scaledSymbol(29)
                    .foregroundStyle(Color.chosenAccent)
                    .accessibilityHidden(true)
                Text(NSLocalizedString("Drag your books or a folder here", comment: "Onboarding: drop area, on a Mac"))
                    .scaledFont(16.5, weight: .semibold)
                    .foregroundStyle(Color.ink)
                Text(NSLocalizedString("or click to choose them", comment: "Onboarding: second line of the drop area"))
                    .scaledFont(14)
                    .foregroundStyle(Color.ink.opacity(0.84))
            }
            .multilineTextAlignment(.center)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 128)
            .background(isTargeted ? Color.ink.opacity(0.12) : Color.calmFill, in: .rect(cornerRadius: 24))
            .overlay {
                RoundedRectangle(cornerRadius: 24)
                    .strokeBorder(
                        isTargeted ? Color.chosenAccent : Color.ink.opacity(0.36),
                        style: StrokeStyle(lineWidth: 2, dash: [6, 5])
                    )
            }
            .contentShape(.rect(cornerRadius: 24))
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.15), value: isTargeted)
    }
}

/// One place books can come from. Tapped, it either goes there or unfolds what to do.
struct OnboardingSourceRow<Detail: View>: View {
    let systemImage: String
    let title: String
    let subtitle: String
    /// Nil when the row goes somewhere rather than unfolding.
    var isExpanded: Bool?
    var hasDivider = true
    let action: () -> Void
    @ViewBuilder let detail: Detail

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withHapticFeedback { action() }
            } label: {
                HStack(spacing: 15) {
                    Image(systemName: systemImage)
                        .scaledSymbol(21, weight: .medium)
                        .foregroundStyle(Color.chosenAccent)
                        .frame(minWidth: 26)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .scaledFont(16.5, weight: .semibold)
                            .foregroundStyle(Color.ink)
                        Text(subtitle)
                            .scaledFont(14.5)
                            .foregroundStyle(Color.ink.opacity(0.78))
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: isExpanded == nil ? "chevron.right" : "chevron.down")
                        .scaledSymbol(14, weight: .semibold)
                        .foregroundStyle(Color.ink.opacity(0.7))
                        .rotationEffect(.degrees(isExpanded == true ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .padding(.vertical, 12)
                .frame(minHeight: 72)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(expansion)

            if isExpanded == true {
                detail
                    .padding(.leading, 41)
                    .padding(.bottom, 16)
                    .transition(.opacity.combined(with: .offset(y: 10)))
            }
        }
        .overlay(alignment: .bottom) {
            if hasDivider { Rectangle().fill(Color.ink.opacity(0.18)).frame(height: 0.5) }
        }
    }

    private var expansion: String {
        switch isExpanded {
        case true?: NSLocalizedString("Expanded", comment: "Accessibility: a row that shows its details")
        case false?: NSLocalizedString("Collapsed", comment: "Accessibility: a row that hides its details")
        case nil: ""
        }
    }
}
