import SwiftUI

/// One step on the line that joins them: a ring while the question is open, a tick once it is answered.
struct PlotStepRow<Passage: View>: View {
    let step: Plotline.Step
    let name: String
    let hint: String
    let isFirst: Bool
    let isLast: Bool
    let isNew: Bool
    let onChapter: () -> Void
    @ViewBuilder let passage: Passage
    /// The mark stays on the first line of larger text.
    @ScaledMetric(relativeTo: .footnote) private var scale: CGFloat = 1

    var body: some View {
        let side = 13 * min(scale, 1.8)
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Rectangle().fill(.tint.opacity(isFirst ? 0 : 0.35)).frame(width: 1.5, height: 5 * scale)
                dot.frame(width: side, height: side)
                Rectangle().fill(.tint.opacity(isLast ? 0 : 0.35)).frame(width: 1.5)
            }
            .accessibilityHidden(true)
            Button {
                withHapticFeedback { onChapter() }
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 7) {
                        Text(name).accentText()
                        if isNew { NewMark() }
                    }
                    .scaledFont(13.5, weight: .semibold)
                    Text(step.text).scaledFont(16).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 16)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(step.isAnswer
                ? NSLocalizedString("Answer", comment: "Accessibility: the step of a plotline that answers it") : "")
            .accessibilityHint(hint)
            passage.padding(.top, -6).padding(.trailing, -9)
        }
        // The line is as tall as the words beside it.
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var dot: some View {
        if step.isAnswer {
            Image(systemName: "checkmark.circle.fill").scaledSymbol(13, weight: .bold).foregroundStyle(.tint)
        } else if isLast {
            Circle().strokeBorder(.tint, lineWidth: 2)
        } else {
            Circle().fill(.tint).padding(2.5)
        }
    }
}

/// Since the listener last looked.
struct NewMark: View {
    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(.tint).frame(width: 6, height: 6).accessibilityHidden(true)
            Text(NSLocalizedString("New", comment: "The Librarian: over an offered book the listener does not have")).accentText()
        }
    }
}
