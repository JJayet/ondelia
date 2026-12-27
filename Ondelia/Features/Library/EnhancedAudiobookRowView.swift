import LibraryModels
import SwiftUI

struct EnhancedAudiobookRowView: View {
    let audiobook: AudiobookModel
    /// Selecting: whether this row is picked. Nil when the library is not selecting.
    var selection: Bool? = nil
    let onTap: () -> Void

    /// The cover grows with the text beside it, so the row keeps its proportions at every type
    /// size instead of pinning a 56-point square next to accessibility-sized words.
    @ScaledMetric(relativeTo: .subheadline) private var coverSize: CGFloat = 56

    private var progressPercentage: Double { audiobook.latestProgress }

    var body: some View {
        Button(action: { withHapticFeedback { onTap() } }) {
            HStack(spacing: 13) {
                CoverArtView(audiobook: audiobook, size: coverSize, cornerRadius: 13)
                    .coverPlace(.shelf, of: .book(audiobook), cornerRadius: 13, pops: 1.08)

                VStack(alignment: .leading, spacing: 6) {
                    Text(audiobook.title ?? AudiobookModel.unknownTitle)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    if audiobook.currentPosition > 0 && !audiobook.isFinished {
                        ProgressLine(value: progressPercentage)
                    }

                    HStack(spacing: 5) {
                        Text(status)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        if audiobook.hardcover != nil {
                            HardcoverLinkMark()
                        }
                        CreditsScanMark(audiobook: audiobook)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if let selection {
                    SelectionMark(isSelected: selection)
                } else if !hasFile {
                    Image(systemName: "icloud.and.arrow.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                } else if audiobook.isFinished {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.green)
                } else {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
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
    var size: CGFloat = 10

    var body: some View {
        Image(systemName: "link")
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(.tertiary)
            .accessibilityLabel(NSLocalizedString("Linked to Hardcover", comment: "Book is linked to a Hardcover entry"))
    }
}
