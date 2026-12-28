import LibraryModels
import SwiftUI

struct TranscriptionView: View {
    let audiobook: AudiobookModel

    /// The transcript follows playback while the sheet is up; see `ChapterTranscript`.
    @State private var transcript: ChapterTranscript
    private let audio = GlobalAudioManager.shared
    private let transcriptionManager = SpeechTranscriptionManager.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var searchText = ""
    @State private var highlightedRange: Range<String.Index>?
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
                TranscriptionHeaderView(
                    searchText: $searchText,
                    transcriptionText: .constant(transcript.text),
                    highlightedRange: $highlightedRange,
                    matchCount: sentences.isEmpty ? nil : searchMatches.count,
                    matchIndex: searchIndex,
                    onPrevious: { stepMatch(-1) },
                    onNext: { stepMatch(1) }
                )

                if !transcript.isLoaded, !transcript.text.isEmpty {
                    // Text is arriving: a thin bar shows how much of the window is left.
                    ProgressView(value: transcriptionManager.transcriptionProgress)
                        .progressViewStyle(.linear)
                        .padding(.horizontal)
                }

                if transcript.text.isEmpty {
                    if transcript.isStreamed {
                        TranscriptionStreamedView(audiobook: audiobook)
                    } else if transcript.request == nil || transcript.failed {
                        TranscriptionEmptyView { withHapticFeedback { transcript.retry() } }
                    } else {
                        Spacer()
                        TranscriptionLoader(
                            progress: transcriptionManager.transcriptionProgress,
                            isDownloadingModel: transcriptionManager.isDownloadingModel
                        )
                        Spacer()
                    }
                } else if !sentences.isEmpty {
                    TranscriptSyncView(
                        sentences: sentences,
                        searchText: searchText,
                        searchFocus: searchFocus,
                        isFollowing: $transcript.followsPlayback
                    ) { time in
                        audio.seek(to: time)
                    }
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            TranscriptionTextView(
                                text: transcript.text,
                                searchText: searchText,
                                highlightedRange: highlightedRange
                            )
                            .id("transcriptionText")
                            .padding()
                        }
                        .onChange(of: highlightedRange) { _, range in
                            guard range != nil else { return }
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.5)) {
                                proxy.scrollTo("transcriptionText", anchor: .center)
                            }
                        }
                    }
                }
            }
            // Typing restarts at the first match; a growing or new window keeps the place.
            .onChange(of: searchText) { refreshMatches(restart: true) }
            .onChange(of: sentences) { refreshMatches(restart: false) }
            .navigationTitle(transcript.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // Plain: the bar already draws glass around its items, and a second capsule
                // on Done sat over the neighbouring buttons.
                ToolbarItem(placement: .confirmationAction) {
                    Button(NSLocalizedString("Done", comment: "Done button")) { withHapticFeedback { dismiss() } }
                }

                ToolbarItemGroup(placement: .topBarLeading) {
                    Button(action: { withHapticFeedback { showingLanguagePicker = true } }) {
                        Image(systemName: "globe")
                    }
                    .accessibilityLabel(NSLocalizedString("Transcription language", comment: "Transcription language picker title"))

                    Button(action: { withHapticFeedback { transcript.refresh() } }) {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(transcript.request == nil || (!transcript.isLoaded && !transcript.failed))
                    .accessibilityLabel(NSLocalizedString("Refresh Transcription", comment: "Transcription: transcribe the chapter again"))
                }
            }
        }
        .tintedSheet()
        .sheet(isPresented: $showingLanguagePicker) {
            TranscriptionLanguagePicker(
                detected: TranscriptionRequest.detectedLanguage(for: audiobook.id),
                selection: languageOverride
            )
        }
        .alert(NSLocalizedString("Transcription Error", comment: "Transcription error alert title"), isPresented: Binding(
            get: { transcript.errorMessage != nil }, set: { if !$0 { transcript.errorMessage = nil } }
        )) {
            Button(NSLocalizedString("OK", comment: "OK button")) { withHapticFeedback {} }
        } message: {
            Text(transcript.errorMessage ?? "")
        }
        .follows(transcript)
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
