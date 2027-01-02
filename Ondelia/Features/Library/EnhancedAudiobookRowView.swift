import LibraryModels
import SwiftUI

struct EnhancedAudiobookRowView: View {
    let audiobook: AudiobookModel
    /// Selecting: whether this row is picked. Nil when the library is not selecting.
    var selection: Bool? = nil
    let onTap: () -> Void

    /// The cover grows with the text beside it, so the row keeps its proportions at every type
    /// size instead of pinning a 56-point square next to accessibility-sized words. Over them, it grows no more.
    @ScaledMetric(relativeTo: .subheadline) private var scaledCover: CGFloat = 56
    private var coverSize: CGFloat { min(scaledCover, 96) }

    private var progressPercentage: Double { audiobook.latestProgress }

    var body: some View {
        Button(action: { withHapticFeedback { onTap() } }) {
            HStack(spacing: 13) {
                RowOrColumn(spacing: 13) {
                    CoverArtView(audiobook: audiobook, size: coverSize, cornerRadius: 13)
                        .accessibilityHidden(true)
                        .coverPlace(.shelf, of: .book(audiobook), cornerRadius: 13, pops: 1.08)

                    VStack(alignment: .leading, spacing: 6) {
                        Text(audiobook.title ?? AudiobookModel.unknownTitle)
                            .font(.subheadline.weight(.semibold))
                            .wrapsWhenLarge(2)

                        if audiobook.currentPosition > 0 && !audiobook.isFinished {
                            ProgressLine(value: progressPercentage)
                        }

                        HStack(spacing: 5) {
                            Text(status)
                                .font(.caption)
                                .foregroundStyle(Color.quietText)
                                .wrapsWhenLarge()
                            if audiobook.hardcover != nil {
                                HardcoverLinkMark()
                            }
                            CreditsScanMark(audiobook: audiobook)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if let selection {
                    SelectionMark(isSelected: selection)
                } else if !hasFile {
                    Image(systemName: "icloud.and.arrow.down")
                        .scaledSymbol(12, weight: .semibold)
                        .foregroundStyle(Color.quietText)
                        .accessibilityHidden(true)
                } else if audiobook.isFinished {
                    Image(systemName: "checkmark")
                        .scaledSymbol(12, weight: .bold)
                        .foregroundStyle(Color.okGreen)
                        .accessibilityHidden(true)
                } else {
                    RowChevron()
                }
            }
            .padding(16)
            .card()
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selection == true ? .isSelected : [])
    }

    /// Synced from another device, or its file went missing: the row says so instead of the time left.
    private var hasFile: Bool { AudiobookManager.shared.isOnDevice(audiobook) }

    /// One line under the title: what state the book is in, and how much of it is left.
    private var status: String {
        let author = audiobook.author ?? AudiobookModel.unknownAuthor
        if !hasFile {
            return String(
                format: NSLocalizedString("%@ · Not on this device", comment: "Author and missing-audio status"),
                author
            )
        }
        if audiobook.isFinished {
            return String(
                format: NSLocalizedString("%@ · Completed", comment: "Author and finished status"),
                author
            )
        }
        if audiobook.currentPosition > 0 {
            return String(
                format: NSLocalizedString("in progress · %@ left", comment: "Remaining listening time"),
                max(audiobook.duration - audiobook.latestPosition, 0).hoursMinutesFormatted
            )
        }
        return String(
            format: NSLocalizedString("%@ · %@", comment: "Author and duration"),
            author,
            audiobook.duration.hoursMinutesFormatted
        )
    }
}

/// The small chain glyph on a book linked to Hardcover: quiet, inline with the meta line.
struct HardcoverLinkMark: View {
    var size: CGFloat = 11

    var body: some View {
        Image(systemName: "link")
            .scaledSymbol(size, weight: .semibold)
            .foregroundStyle(Color.quietText)
            .accessibilityLabel(NSLocalizedString("Linked to Hardcover", comment: "Book is linked to a Hardcover entry"))
    }
}
