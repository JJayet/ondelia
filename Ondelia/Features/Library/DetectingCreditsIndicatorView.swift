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
