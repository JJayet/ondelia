import SwiftUI

/// In the place of a chapter's text while its first words are on their way.
struct TranscriptionLoader: View {
    /// Share of the window recognised so far, 0 to 1. Hidden until the first result lands.
    var progress: Double = 0
    var isDownloadingModel = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 14) {
            wand
            Text(title)
                .scaledFont(17, weight: .semibold)
            Text(explanation)
                .scaledFont(14.5)
                .foregroundStyle(Color.quietText)
            if showsProgress {
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
                    .frame(maxWidth: 220)
                    .padding(.top, 4)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(title). \(explanation)"))
        .accessibilityValue(showsProgress ? progress.formatted(.percent.precision(.fractionLength(0))) : "")
        .accessibilityAddTraits(.updatesFrequently)
    }

    private var showsProgress: Bool { progress > 0 && !isDownloadingModel }

    private var title: String {
        isDownloadingModel
            ? NSLocalizedString("Downloading language model…", comment: "Transcription loader: the speech model is being fetched")
            : NSLocalizedString("The text of this chapter is on its way", comment: "Reading along: the chapter is being transcribed")
    }

    private var explanation: String {
        NSLocalizedString(
            "It is written on your device, from the voice. You can go on listening.",
            comment: "Reading along: the chapter is being transcribed"
        )
    }

    private var wand: some View {
        Image(systemName: "wand.and.sparkles.inverse")
            .font(.system(size: 30))
            .foregroundStyle(.tint)
            .phaseAnimator([false, true]) { wand, isWaving in
                wand
                    .symbolEffect(.wiggle.byLayer, value: isWaving && !reduceMotion)
                    .symbolEffect(.breathe.byLayer, value: isWaving && !reduceMotion)
            }
    }
}

#Preview {
    TranscriptionLoader(progress: 0.4)
        .preferredColorScheme(.dark)
}
