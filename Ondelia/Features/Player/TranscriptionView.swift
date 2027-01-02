import LibraryModels
import SwiftUI

struct TranscriptionView: View {
    let audiobook: AudiobookModel

    /// The transcript follows playback while the sheet is up; see `ChapterTranscript`.
    @State private var transcript: ChapterTranscript
    private let audio = GlobalAudioManager.shared
    private let transcriptionManager = SpeechTranscriptionManager.shared
    @Environment(\.dismiss) private var dismiss

    @State private var searchText = ""
    @State private var searchMatches: [TranscriptMatch] = []
    @State private var searchIndex: Int?
    @State private var showingLanguagePicker = false

    init(audiobook: AudiobookModel) {
        self.audiobook = audiobook
        _transcript = State(initialValue: ChapterTranscript(of: audiobook))
    }

    /// The book's chosen language. Stored per book; changing it re-keys the request, and the
    /// cache is keyed by language too, so the old transcript cannot come back in its place.
    private var languageOverride: Binding<String?> {
        Binding(
            get: { TranscriptionRequest.storedLanguage(for: audiobook.id) },
            set: { language in
                TranscriptionRequest.storeLanguage(language, for: audiobook.id)
                transcript.updateRequest()
            }
        )
    }

    private var sentences: [TranscriptSentence] { transcript.sentences }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if !searchText.isEmpty, !sentences.isEmpty {
                    TranscriptMatchBar(count: searchMatches.count, index: searchIndex) { stepMatch($0) }
                }

                if !transcript.isLoaded, !transcript.text.isEmpty {
                    // Text is arriving: a thin bar shows how much of the window is left.
                    ProgressView(value: transcriptionManager.transcriptionProgress)
                        .progressViewStyle(.linear)
                        .padding(.horizontal)
                        .accessibilityLabel(NSLocalizedString(
                            "The text of this chapter is on its way", comment: "Reading along: the chapter is being transcribed"
                        ))
                }

                text
            }
            .searchable(
                text: $searchText, prompt: NSLocalizedString("Search the Text", comment: "Transcript: search field placeholder")
            )
            .onSubmit(of: .search) { stepMatch(1) }
            // Typing restarts at the first match; a growing or new window keeps the place.
            .onChange(of: searchText) { refreshMatches(restart: true) }
            .onChange(of: sentences) { refreshMatches(restart: false) }
            .navigationTitle(transcript.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { withHapticFeedback { dismiss() } }
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button(action: { withHapticFeedback { showingLanguagePicker = true } }) {
                        Image(systemName: "globe")
                    }
                    .accessibilityLabel(NSLocalizedString("Transcription Language", comment: "Transcription language picker title"))

                    Button(action: { withHapticFeedback { transcript.refresh() } }) {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(transcript.request == nil || (!transcript.isLoaded && !transcript.failed))
                    .accessibilityLabel(NSLocalizedString("Refresh Transcription", comment: "Transcription: transcribe the chapter again"))
                }
            }
            .navigationDestination(isPresented: $showingLanguagePicker) {
                TranscriptionLanguagePicker(
                    detected: TranscriptionRequest.detectedLanguage(for: audiobook.id),
                    selection: languageOverride
                )
            }
        }
        .tintedSheet()
        .follows(transcript)
    }

    @ViewBuilder
    private var text: some View {
        if !sentences.isEmpty {
            TranscriptSyncView(
                sentences: sentences,
                searchText: searchText,
                searchFocus: searchFocus,
                isFollowing: $transcript.followsPlayback
            ) { time in
                audio.seek(to: time)
            }
        } else if !transcript.text.isEmpty {
            ScrollView {
                TranscriptionTextView(text: transcript.text, searchText: searchText).padding()
            }
        } else if transcript.isStreamed {
            TranscriptionStreamedView(audiobook: audiobook)
        } else if transcript.isLoaded {
            TranscriptionEmptyView(reason: transcript.problem) { withHapticFeedback { transcript.refresh() } }
        } else if transcript.failed || transcript.isMissing {
            TranscriptionEmptyView(reason: transcript.problem) { withHapticFeedback { transcript.retry() } }
        } else {
            TranscriptionLoader(
                progress: transcriptionManager.transcriptionProgress,
                isDownloadingModel: transcriptionManager.isDownloadingModel
            )
            .frame(maxHeight: .infinity)
            .scrollsWhenLarge()
        }
    }

    // MARK: - Search

    private var searchFocus: TranscriptMatch? {
        searchIndex.flatMap { searchMatches.indices.contains($0) ? searchMatches[$0] : nil }
    }

    private func refreshMatches(restart: Bool) {
        searchMatches = sentences.matches(of: searchText)
        searchIndex = searchMatches.isEmpty ? nil : restart ? 0 : min(searchIndex ?? 0, searchMatches.count - 1)
    }

    /// Moves to the next (1) or previous (-1) occurrence, wrapping at either end.
    private func stepMatch(_ delta: Int) {
        let count = searchMatches.count
        guard count > 0 else { return }
        searchIndex = ((searchIndex ?? 0) + delta + count) % count
    }
}

#Preview {
    TranscriptionView(audiobook: PreviewContent.audiobook())
}
