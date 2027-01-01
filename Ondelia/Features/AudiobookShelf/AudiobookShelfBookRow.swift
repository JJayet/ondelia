import AudiobookShelfClient
import LibraryModels
import SwiftUI

/// A server book that has not joined the Library, drawn like `EnhancedAudiobookRowView` so it
/// sits in the Library list beside the books that have. Tapping streams it, which makes it
/// join, or downloads it, as `TapAction` says; a long press offers the other.
struct AudiobookShelfBookRow: View {
    let item: AudiobookShelfAPI.Item
    /// Its place in the Library's table; nil for a card of its list.
    var line: Int?

    @Environment(\.audiobookShelfPlay) private var play
    @ScaledMetric(relativeTo: .subheadline) private var coverSize: CGFloat = 56
    private let service = AudiobookShelfService.shared

    var body: some View {
        Button {
            withHapticFeedback { service.open(item, local: nil, with: play?.run) }
        } label: {
            if let line { tableLine(line) } else { listCard }
        }
        .buttonStyle(.plain)
        .contextMenu { AudiobookShelfItemMenu(item: item, isOnDevice: false, joined: false) }
    }

    private var title: String { item.title.isEmpty ? AudiobookModel.unknownTitle : item.title }

    private var listCard: some View {
        HStack(spacing: 13) {
            AudiobookShelfCover(item: item.id, title: item.title, size: coverSize, cornerRadius: 13)
                .overlay { transferOverlay }

            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(status)
                    .font(.caption)
                    .foregroundStyle(Color.quietText)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            trailing
        }
        .padding(16)
        .card()
    }

    private func tableLine(_ line: Int) -> some View {
        LibraryTableLine(
            title: title,
            author: item.author ?? "",
            progress: nil,
            duration: item.media.duration ?? 0,
            isBanded: line.isMultiple(of: 2)
        ) {
            AudiobookShelfCover(item: item.id, title: item.title, size: 36, cornerRadius: 6)
                .overlay { transferOverlay }
        } marks: {
            trailing
        }
    }

    @ViewBuilder
    private var trailing: some View {
        if service.preparingStreams.contains(item.id) {
            ProgressView()
        } else {
            Image(systemName: "icloud")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.quietText)
                .accessibilityLabel(NSLocalizedString("On the server", comment: "Server audiobook not in the Library"))
        }
    }

    private var status: String {
        String(
            format: NSLocalizedString("%@ · %@", comment: "Author and duration"),
            item.author ?? AudiobookModel.unknownAuthor,
            (item.media.duration ?? 0).hoursMinutesFormatted
        )
    }

    @ViewBuilder private var transferOverlay: some View {
        if let progress = service.downloads[item.id] {
            AudiobookShelfTransferOverlay(fraction: progress.fraction)
        } else if service.importing.contains(item.id) {
            AudiobookShelfTransferOverlay(fraction: nil)
        }
    }
}
