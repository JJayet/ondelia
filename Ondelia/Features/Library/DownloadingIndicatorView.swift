import SwiftUI

/// AudiobookShelf downloads in flight, one row each, above the shelf — the download half of
/// what `ImportingIndicatorView` shows once the file has arrived.
struct DownloadingIndicatorView: View {
    private let service = AudiobookShelfService.shared

    var body: some View {
        let downloads = service.downloads.sorted {
            $0.value.title.localizedStandardCompare($1.value.title) == .orderedAscending
        }
        VStack(spacing: 8) {
            ForEach(downloads, id: \.key) { id, progress in
                row(id: id, progress: progress)
            }
        }
    }

    private func row(id: String, progress: AudiobookShelfService.DownloadProgress) -> some View {
        RowOrColumn(spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: progress.isPaused ? "pause.circle.fill" : "arrow.down.circle.fill")
                    .scaledSymbol(17)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                lines(progress)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(progress.fraction?.formatted(.percent.precision(.fractionLength(0))) ?? "")
            }
            HStack(spacing: 4) {
                AudiobookShelfPauseButton(item: id, isPaused: progress.isPaused)
                    .font(.system(size: 20))
                    .foregroundStyle(Color.quietText)
                CardCrossButton(
                    label: NSLocalizedString("Cancel Download", comment: "AudiobookShelf: cancel download button")
                ) { service.cancelDownload(id: id) }
            }
        }
        .padding()
        .card(cornerRadius: 20)
    }

    private func lines(_ progress: AudiobookShelfService.DownloadProgress) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(progress.status)
                .font(.subheadline)
                .foregroundStyle(Color.primaryText)
            if !progress.title.isEmpty {
                Text(progress.title)
                    .font(.caption)
                    .foregroundStyle(Color.quietText)
                    .wrapsWhenLarge()
            }
            Text(amount(progress))
                .font(.caption2)
                .foregroundStyle(Color.quietText)
                .monospacedDigit()
            // A zipped folder is sent without a size, so only its bytes so far are known.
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
    }

    private func amount(_ progress: AudiobookShelfService.DownloadProgress) -> String {
        let received = progress.received.formatted(.byteCount(style: .file))
        guard let expected = progress.expected else { return received }
        return "\(received) / \(expected.formatted(.byteCount(style: .file)))"
    }
}

/// At the end of one of these cards: stops what it tells, or closes it.
struct CardCrossButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button { withHapticFeedback { action() } } label: {
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 20))
                .foregroundStyle(Color.quietText)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
    }
}

/// Pauses a download, or goes on with it.
struct AudiobookShelfPauseButton: View {
    let item: String
    let isPaused: Bool
    /// In a menu, where the icon alone would say too little.
    var showsTitle = false
    private let service = AudiobookShelfService.shared

    var body: some View {
        Button {
            withHapticFeedback { isPaused ? service.resumeDownload(id: item) : service.pauseDownload(id: item) }
        } label: {
            if showsTitle {
                Label(title, systemImage: isPaused ? "play" : "pause")
            } else {
                Image(systemName: isPaused ? "play.circle.fill" : "pause.circle.fill")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                    .accessibilityLabel(title)
            }
        }
        .buttonStyle(.borderless)
    }

    private var title: String {
        isPaused
            ? NSLocalizedString("Resume Download", comment: "AudiobookShelf: go on with a paused download")
            : NSLocalizedString("Pause Download", comment: "AudiobookShelf: pause a download")
    }
}

extension AudiobookShelfService.DownloadProgress {
    @MainActor var isWaiting: Bool { isPaused || (isWiFiOnly && !NetworkPath.shared.hasWiFi) }

    /// "Downloading…", or why it is not moving.
    @MainActor var status: String {
        if isPaused { return NSLocalizedString("Paused", comment: "AudiobookShelf download status: paused") }
        if isWiFiOnly, !NetworkPath.shared.hasWiFi {
            return NSLocalizedString("Waiting for Wi-Fi", comment: "AudiobookShelf download status: kept off mobile data")
        }
        return NSLocalizedString("Downloading…", comment: "AudiobookShelf download status in the library")
    }
}
