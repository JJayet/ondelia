import LibraryModels
import SwiftUI

/// The scan for credits in flight, as a row above the shelf, like a download.
struct DetectingCreditsIndicatorView: View {
    private let detector = CreditsDetector.shared

    var body: some View {
        if let progress = detector.progress {
            HStack(spacing: 12) {
                Image(systemName: "wand.and.stars")
                    .scaledSymbol(17)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(NSLocalizedString("Detecting credits…", comment: "An audiobook is being scanned for its credits"))
                        .font(.subheadline)
                        .foregroundStyle(Color.primaryText)
                    if !progress.title.isEmpty {
                        Text(progress.title)
                            .font(.caption)
                            .foregroundStyle(Color.quietText)
                            .wrapsWhenLarge()
                    }
                    // Until the audiobook's files are measured, how much there is to hear is not known.
                    if let fraction = progress.fraction {
                        ProgressLine(value: fraction, height: 3)
                            .padding(.top, 4)
                    } else {
                        ProgressView()
                            .progressViewStyle(.linear)
                            .controlSize(.mini)
                            .padding(.top, 4)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityValue(progress.fraction?.formatted(.percent.precision(.fractionLength(0))) ?? "")
                CardCrossButton(label: NSLocalizedString("Cancel", comment: "Cancel button")) {
                    detector.cancel(progress.audiobookID)
                }
            }
            .padding()
            .card(cornerRadius: 20)
        }
    }
}

/// The same on the audiobook's own page, a row like its download's, and why ChatGPT did not answer. A view of its
/// own, so its progress redraws this row and not the page.
struct BookCreditsActivityRow: View {
    let audiobook: AudiobookModel
    private let detector = CreditsDetector.shared

    var body: some View {
        if detector.isBusy(with: audiobook.id) {
            BookPageRow(
                title: NSLocalizedString("Detecting credits…", comment: "An audiobook is being scanned for its credits"),
                value: fraction?.formatted(.percent.precision(.fractionLength(0))) ?? "",
                symbol: "xmark.circle.fill",
                symbolStyle: AnyShapeStyle(Color.quietText)
            )
            // The cross alone: a tap elsewhere on the row would stop it by mistake.
            .overlay(alignment: .trailing) {
                Button { withHapticFeedback { detector.cancel(audiobook.id) } } label: {
                    Color.clear.frame(width: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(NSLocalizedString("Cancel", comment: "Cancel button"))
            }
        } else if let missed = detector.missedAnswer, missed.audiobookID == audiobook.id {
            MissedCreditsAnswerView(missed: missed).padding(.vertical, 12)
        }
    }

    /// Nil while it waits for another audiobook's scan, or for its files to be measured.
    private var fraction: Double? {
        detector.progress.flatMap { $0.audiobookID == audiobook.id ? $0.fraction : nil }
    }
}

/// ChatGPT was to detect the credits and did not: why, and that this device did it instead. Nothing falls
/// back to the device in silence.
struct MissedCreditsAnswerView: View {
    let missed: CreditsDetector.MissedAnswer

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "wand.and.stars")
                .scaledSymbol(17)
                .foregroundStyle(Color.quietText)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(NSLocalizedString(
                    "Credits detected without ChatGPT",
                    comment: "ChatGPT did not answer, the device detected them by itself"
                ))
                    .font(.subheadline)
                    .foregroundStyle(Color.primaryText)
                if !missed.title.isEmpty {
                    Text(missed.title)
                        .font(.caption)
                        .foregroundStyle(Color.quietText)
                        .wrapsWhenLarge()
                }
                Text(reason)
                    .font(.caption)
                    .foregroundStyle(Color.quietText)
                if missed.failure == .limitReached, let usage = ChatGPTAccount.usageURL {
                    Link(ChatGPTAccountRow.usageTitle, destination: usage)
                        .font(.caption.weight(.semibold))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            CardCrossButton(label: NSLocalizedString("Close", comment: "Close button")) {
                CreditsDetector.shared.dismissMissedAnswer()
            }
        }
        .padding()
        .card(cornerRadius: 20)
    }

    /// A refusal is worded for the Librarian, who can be asked another way.
    private var reason: String {
        (missed.failure == .refused ? ChatGPTFailure.unreadable : missed.failure).message
    }
}
