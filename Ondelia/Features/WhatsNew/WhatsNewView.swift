import SwiftUI

struct WhatsNewView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                Text(String(
                    format: NSLocalizedString("What’s New in Ondelia %@", comment: "What's New title, %@ is the version"),
                    WhatsNew.version
                ))
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 6)

                ForEach(WhatsNew.highlights) {
                    HighlightRow(highlight: $0)
                        .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 44)
            .padding(.bottom, 20)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                withHapticFeedback { dismiss() }
            } label: {
                Text(NSLocalizedString("Continue", comment: "Onboarding: next page button"))
                    .scaledFont(17, weight: .semibold)
                    .foregroundStyle(Color.onAccent)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 52)
            }
            .buttonStyle(.glassProminent)
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
            .frame(maxWidth: 620)
        }
        .background(PageBackground())
    }
}

/// One highlight: its symbol, its name, a sentence.
private struct HighlightRow: View {
    let highlight: WhatsNew.Highlight

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: highlight.symbol)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(.tint)
                .frame(width: 30)

            VStack(alignment: .leading, spacing: 3) {
                Text(highlight.title)
                    .font(.headline)
                Text(highlight.detail)
                    .font(.subheadline)
                    .foregroundStyle(.primary.opacity(0.75))
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

extension View {
    /// Shows the highlights once, at the first launch after an update that has some.
    func presentsWhatsNew() -> some View { modifier(WhatsNewPresenter()) }
}

private struct WhatsNewPresenter: ViewModifier {
    @AppStorage(WhatsNew.seenKey) private var seen: String?
    @AppStorage(OnboardingView.completedKey) private var onboardingCompleted = false
    @State private var isPresented = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard !WhatsNew.suppressed else { return }
                isPresented = WhatsNew.shouldShow(seen: seen, isNewListener: !onboardingCompleted)
                seen = WhatsNew.version
            }
            .sheet(isPresented: $isPresented) { WhatsNewView() }
    }
}

#Preview("What's New") {
    WhatsNewView()
}
