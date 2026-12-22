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
        HStack(spacing: 12) {
            Image(systemName: progress.isPaused ? "pause.circle.fill" : "arrow.down.circle.fill")
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(progress.status)
                    .font(.subheadline)
                    .foregroundStyle(Color.primaryText)
                if !progress.title.isEmpty {
                    Text(progress.title)
                        .font(.caption)
                        .foregroundStyle(Color.secondaryText)
                        .lineLimit(1)
                }
                Text(amount(progress))
                    .font(.caption2)
                    .foregroundStyle(Color.secondaryText)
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
            Spacer()
            AudiobookShelfPauseButton(item: id, isPaused: progress.isPaused)
                .font(.system(size: 20))
                .foregroundStyle(.secondary)
            Button {
                withHapticFeedback { service.cancelDownload(id: id) }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(NSLocalizedString("Cancel Download", comment: "AudiobookShelf: cancel download button"))
        }
        .padding()
        .glassEffect(in: .rect(cornerRadius: 12))
    }

    private func amount(_ progress: AudiobookShelfService.DownloadProgress) -> String {
        let received = progress.received.formatted(.byteCount(style: .file))
        guard let expected = progress.expected else { return received }
        return "\(received) / \(expected.formatted(.byteCount(style: .file)))"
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

    /// "Downloading...", or why it is not moving.
    @MainActor var status: String {
        if isPaused { return NSLocalizedString("Paused", comment: "AudiobookShelf download status: paused") }
        if isWiFiOnly, !NetworkPath.shared.hasWiFi {
            return NSLocalizedString("Waiting for Wi-Fi", comment: "AudiobookShelf download status: kept off mobile data")
        }
        return NSLocalizedString("Downloading...", comment: "AudiobookShelf download status in the library")
    }
}
