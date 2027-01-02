import LibraryModels
import SwiftUI

struct AudiobookGridItemView: View {
    let audiobook: AudiobookModel
    var columns: Int = 2
    let onTap: () -> Void

    private var titleFontSize: CGFloat { columns >= 3 ? 11.5 : 12.5 }

    private var isStarted: Bool { audiobook.currentPosition > 0 && !audiobook.isFinished }

    /// The time left once started, the whole length before.
    private var meta: String {
        if audiobook.isFinished { return NSLocalizedString("Completed", comment: "Filter: completed books") }
        return isStarted ? audiobook.timeLeft.timeLeftLabel : audiobook.duration.hoursMinutesFormatted
    }

    var body: some View {
        Button(action: { withHapticFeedback { onTap() } }) {
            VStack(alignment: .leading, spacing: 8) {
                CoverArtView(audiobook: audiobook, size: nil)
                    .accessibilityHidden(true)
                    .overlay(alignment: .topLeading) {
                        if !AudiobookManager.shared.isOnDevice(audiobook) {
                            Image(systemName: "icloud.and.arrow.down")
                                .font(.system(size: 12, weight: .semibold))
                                .padding(6)
                                .background(.black.opacity(0.45), in: Circle())
                                .foregroundStyle(.white)
                                .padding(6)
                                .accessibilityLabel(NSLocalizedString("Not on this device", comment: "Missing audio badge"))
                        }
                    }
                    .coverPlace(.shelf, of: .book(audiobook), cornerRadius: 16, pops: 1.08)

                Text(audiobook.title ?? AudiobookModel.unknownTitle)
                    .scaledFont(titleFontSize, weight: .semibold)
                    .lineLimit(columns >= 4 ? 1 : 2, reservesSpace: true)
                    .multilineTextAlignment(.leading)

                if columns < 4 {
                    HStack(spacing: 4) {
                        Text(meta)
                            .scaledFont(11)
                            .foregroundStyle(isStarted ? Color.primary : Color.quietText)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        if audiobook.hardcover != nil {
                            HardcoverLinkMark()
                        }
                        CreditsScanMark(audiobook: audiobook)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
