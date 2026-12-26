import SwiftUI

/// The scan for credits in flight, as a row above the shelf, like a download.
struct DetectingCreditsIndicatorView: View {
    private let detector = CreditsDetector.shared

    var body: some View {
        if let progress = detector.progress {
            HStack(spacing: 12) {
                Image(systemName: "wand.and.stars")
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 4) {
                    Text(NSLocalizedString("Detecting credits…", comment: "An audiobook is being scanned for its credits"))
                        .font(.subheadline)
                        .foregroundStyle(Color.primaryText)
                    if !progress.title.isEmpty {
                        Text(progress.title)
                            .font(.caption)
                            .foregroundStyle(Color.secondaryText)
                            .lineLimit(1)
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
                Spacer()
                Button {
                    withHapticFeedback { detector.cancel(progress.audiobookID) }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(NSLocalizedString("Cancel", comment: "Cancel button"))
            }
            .padding()
            .glassEffect(in: .rect(cornerRadius: 12))
        }
    }
}

/// ChatGPT was to detect the credits and did not: why, and that this device did it instead. Nothing falls
/// back to the device in silence.
struct MissedCreditsAnswerView: View {
    let missed: CreditsDetector.MissedAnswer

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "wand.and.stars")
                .foregroundStyle(.secondary)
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
                        .foregroundStyle(Color.secondaryText)
                        .lineLimit(1)
                }
                Text(reason)
                    .font(.caption)
                    .foregroundStyle(Color.secondaryText)
                if missed.failure == .limitReached, let usage = ChatGPTAccount.usageURL {
                    Link(ChatGPTAccountRow.usageTitle, destination: usage)
                        .font(.caption.weight(.semibold))
                }
            }
            Spacer()
            Button {
                withHapticFeedback { CreditsDetector.shared.dismissMissedAnswer() }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(NSLocalizedString("Close", comment: "Close button"))
        }
        .padding()
        .glassEffect(in: .rect(cornerRadius: 12))
    }

    /// A refusal is worded for the Librarian, who can be asked another way.
    private var reason: String {
        (missed.failure == .refused ? ChatGPTFailure.unreadable : missed.failure).message
    }
}
