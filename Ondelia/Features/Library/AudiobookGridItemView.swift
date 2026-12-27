import LibraryModels
import SwiftUI

struct AudiobookGridItemView: View {
    let audiobook: AudiobookModel
    var columns: Int = 2
    let onTap: () -> Void

    private var titleFontSize: CGFloat { columns >= 3 ? 11.5 : 12.5 }
    private var metaFontSize: CGFloat { columns >= 3 ? 10 : 11 }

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
                    .lineLimit(1)

                if columns < 4 {
                    HStack(spacing: 4) {
                        Text(meta)
                            .scaledFont(metaFontSize)
                            .foregroundStyle(isStarted ? .primary : .secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        if audiobook.hardcover != nil {
                            HardcoverLinkMark(size: metaFontSize - 1)
                        }
                        CreditsScanMark(audiobook: audiobook, size: metaFontSize - 1)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
