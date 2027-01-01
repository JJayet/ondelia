import SwiftUI

struct WhatsNewView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                Text(NSLocalizedString("What’s new with Ondelia?", comment: "What's New title, which never says the version"))
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 6)
                .comesUp(0)

                ForEach(Array(WhatsNew.highlights.enumerated()), id: \.element.id) { index, highlight in
                    HighlightRow(highlight: highlight, order: index + 1)
                        .accessibilityElement(children: .combine)
                        .comesUp(index + 1)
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
            .comesUp(WhatsNew.highlights.count + 1)
        }
        .background(PageBackground())
    }
}

private extension View {
    /// One part after another, once most of the sheet is up.
    func comesUp(_ order: Int) -> some View { rises(order, every: Arrival.step, after: Arrival.start) }
}

private enum Arrival {
    static let start = 0.2
    static let step = 0.07
}

/// One highlight: its symbol, which draws itself as the row comes up, its name, a sentence.
private struct HighlightRow: View {
    let highlight: WhatsNew.Highlight
    let order: Int
    @State private var isDrawn = false
    @ScaledMetric(relativeTo: .title3) private var scale: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: highlight.symbol)
                .scaledSymbol(20, weight: .medium)
                .foregroundStyle(.tint)
                .symbolEffect(.drawOn, isActive: !isDrawn && !reduceMotion)
                .frame(width: 30 * min(scale, 1.8))
                .task {
                    try? await Task.sleep(for: .seconds(Arrival.start + Double(order) * Arrival.step + 0.1))
                    isDrawn = true
                }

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
            .task {
                guard !WhatsNew.suppressed else { return }
                let isDue = WhatsNew.shouldShow(seen: seen, isNewListener: !onboardingCompleted)
                // The Library first: over one still loading, the symbols would stop halfway.
                if isDue { try? await Task.sleep(for: .seconds(1)) }
                guard !Task.isCancelled else { return }
                isPresented = isDue
                seen = WhatsNew.version
            }
            .sheet(isPresented: $isPresented) { WhatsNewView() }
    }
}

#Preview("What's New") {
    WhatsNewView()
}
