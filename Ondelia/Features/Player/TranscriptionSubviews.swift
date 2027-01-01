import LibraryModels
import SwiftUI

/// Over the transcript while it is searched: which result is shown, and the way to the others.
struct TranscriptMatchBar: View {
    let count: Int
    let index: Int?
    /// 1 for the next result, -1 for the one before.
    let onStep: (Int) -> Void

    private var place: String {
        guard count > 0 else { return NSLocalizedString("No results", comment: "No results title") }
        return String(
            format: NSLocalizedString("%d of %d", comment: "Owned volumes out of the whole series"), (index ?? 0) + 1, count
        )
    }

    var body: some View {
        HStack(spacing: 0) {
            Text(place)
                .scaledFont(14, weight: .medium)
                .monospacedDigit()
                .foregroundStyle(Color.quietText)
                .frame(maxWidth: .infinity, alignment: .leading)
            step(-1, NSLocalizedString("Previous Result", comment: "Transcription search: go to the previous occurrence"), "chevron.up")
            step(1, NSLocalizedString("Next Result", comment: "Transcription search: go to the next occurrence"), "chevron.down")
        }
        .padding(.leading, 20)
        .padding(.trailing, 8)
        .overlay(alignment: .bottom) { SheetHairline() }
    }

    private func step(_ delta: Int, _ name: String, _ symbol: String) -> some View {
        Button {
            withHapticFeedback { onStep(delta) }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.tint)
                .frame(width: 48, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(count == 0)
        .accessibilityLabel(name)
        // Read again as it changes: nothing else says that the list moved.
        .accessibilityValue(place)
    }
}

// MARK: - Empty State View
struct TranscriptionEmptyView: View {
    /// Why there is no text.
    let reason: String?
    let onStartTranscription: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "doc.text")
                .font(.system(size: 60))
                .foregroundStyle(Color.quietText)
                .accessibilityHidden(true)

            VStack(spacing: 8) {
                Text(NSLocalizedString("No transcription available", comment: "No transcription available title"))
                    .font(.title2)
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.primaryText)
                if let reason {
                    Text(reason)
                        .scaledFont(15)
                        .foregroundStyle(Color.quietText)
                }
            }
            .multilineTextAlignment(.center)
            .accessibilityElement(children: .combine)

            Button(NSLocalizedString("Try Again", comment: "Retry button"), action: onStartTranscription)
                .buttonStyle(.glass)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .scrollsWhenLarge()
    }
}

/// A streamed book has no file to transcribe: offer to download it. When the download lands,
/// the player switches to the file and the transcript loads.
struct TranscriptionStreamedView: View {
    let audiobook: AudiobookModel

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "icloud")
                .font(.system(size: 60))
                .foregroundStyle(Color.quietText)
                .accessibilityHidden(true)

            Text(TranscriptionError.streamed.localizedDescription)
                .font(.title3)
                .fontWeight(.semibold)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.primaryText)

            AudiobookShelfDownloadButton(book: audiobook)
                .frame(maxWidth: 280)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .scrollsWhenLarge()
    }
}

// MARK: - Text View

/// A transcript from before the words were timed: one text, which cannot follow the voice.
struct TranscriptionTextView: View {
    let text: String
    let searchText: String

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(NSLocalizedString("Transcribed", comment: "Transcription completed status"), systemImage: "checkmark.circle")
                .foregroundStyle(Color.okGreen)
                .font(.caption)

            Divider()

            Text(attributedText)
                .font(.body)
                .lineSpacing(4)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding()
        .background(Color.calmFill)
        .clipShape(.rect(cornerRadius: 12))
    }

    private var attributedText: AttributedString {
        var attributed = AttributedString(text)
        for range in text.ranges(ofCaseInsensitive: searchText) {
            // No highlight rather than a crash if the range does not map across.
            guard let range = Range(range, in: attributed) else { continue }
            attributed[range].backgroundColor = .yellow
            attributed[range].foregroundColor = .black
        }
        return attributed
    }
}
