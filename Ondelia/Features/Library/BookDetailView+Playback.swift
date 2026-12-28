import LibraryModels
import SwiftUI

// MARK: - What plays the audiobook, on its page

extension BookDetailView {
    @ViewBuilder
    var pagePlayback: some View {
        let hasFile = AudiobookManager.shared.hasFile(audiobook)
        if hasFile || AudiobookShelfService.shared.canStream(audiobook) {
            VStack(spacing: 0) {
                pagePlayButton
                RecapButton(audiobook: audiobook) { openRecap(speaking: true) }.padding(.top, 10)
                progressLine
            }
        } else {
            VStack(spacing: 8) {
                Label(NSLocalizedString("Not on this device", comment: "Missing audio badge"), systemImage: "icloud.and.arrow.down")
                    .scaledFont(15.5, weight: .semibold)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(.primary.opacity(0.1), in: Capsule())
                Text(NSLocalizedString(
                    "Import the same audio file on this device to play it here.",
                    comment: "Missing audio explanation"
                ))
                .scaledFont(12.5)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                progressLine
            }
        }
    }

    private var pagePlayButton: some View {
        Button(action: togglePlayback) {
            HStack(spacing: 9) {
                if isLoaded {
                    PlayPauseIcon(tint: .onAccent).font(.system(size: 16, weight: .bold))
                } else {
                    Image(systemName: "play.fill").font(.system(size: 16, weight: .bold))
                }
                Text(playTitle)
                    .scaledFont(16.5, weight: .bold)
                    .lineLimit(1)
            }
            .foregroundStyle(Color.onAccent)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(.tint, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityIdentifiers.Library.resumeButton)
    }

    private var playTitle: String {
        if isLoaded, audioManager.playbackState == .playing {
            return NSLocalizedString("Pause", comment: "Pause playback")
        }
        // Played again, it starts from its beginning.
        if audiobook.isFinished {
            return NSLocalizedString("Listen Again", comment: "Book page: play a finished audiobook from its start")
        }
        guard audiobook.currentPosition > 0 else {
            return NSLocalizedString("Start", comment: "Book page: play an audiobook never listened to")
        }
        let resume = NSLocalizedString("Resume", comment: "Wide shelf: eyebrow over the book to pick up")
        return currentChapter.map { "\(resume) · \($0.displayTitle)" } ?? resume
    }

    private func togglePlayback() {
        withHapticFeedback(.medium) {}
        // "Listen Again". Playing its last seconds, a finished one is paused like any other.
        let startsOver = audiobook.isFinished && !(isLoaded && audioManager.playbackState == .playing)
        if isLoaded {
            guard audioManager.playbackState != .loading else { return }
            if startsOver { audioManager.playFromStart(audiobook) } else { audioManager.togglePlayback() }
            return
        }
        interrupted = audioManager.playbackState == .playing ? audioManager.currentAudiobook : nil
        if startsOver {
            audioManager.playFromStart(audiobook)
        } else {
            audioManager.loadAudiobook(audiobook)
            audioManager.startPlaybackAfterOpeningBook()
        }
    }

    @ViewBuilder
    private var progressLine: some View {
        if audiobook.currentPosition > 0 {
            VStack(spacing: 8) {
                ProgressLine(value: audiobook.latestProgress, height: 5)
                HStack {
                    Text(String(
                        format: NSLocalizedString("%d%% listened", comment: "Percent of the book heard"),
                        Int(audiobook.latestProgress * 100)
                    ))
                    Spacer()
                    Text(audiobook.timeLeft.timeLeftLabel)
                }
                .scaledFont(13)
                .monospacedDigit()
                .foregroundStyle(.secondary)
            }
            .padding(.top, 18)
        } else {
            Text(
                [
                    audiobook.duration.hoursMinutesFormatted,
                    chapters.isEmpty ? nil : String(
                        format: NSLocalizedString("%d chapters", comment: "Chapter count chip"), chapters.count
                    )
                ].compactMap { $0 }.joined(separator: " · ")
            )
            .scaledFont(13.5)
            .foregroundStyle(.secondary)
            .padding(.top, 14)
        }
    }
}
