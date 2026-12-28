import Foundation
import LibraryModels

// MARK: - While the listener listens
//
// What a note or a recap needs is done as the audiobook plays, not when somebody waits for it.
extension ChapterNotes {
    /// Playback went into another chapter by itself: the one behind has a note to write, and a recap that
    /// starts by itself has to be there before it is wanted.
    func chapterEnded(in audiobook: AudiobookModel) {
        guard isOn(), canWrite else { return }
        let id = audiobook.id
        Task {
            await catchUp(on: audiobook)
            // Turned off meanwhile, here or on another device.
            guard isOn(), RecapPlan.startsAlone, isInLibrary(id) else { return }
            _ = try? await recap(of: audiobook, isAsked: false)
        }
    }

    /// The audiobook plays on: every five minutes of it are written down as they pass, so that little is left to
    /// hear when a note or a recap is wanted.
    func played(_ audiobook: AudiobookModel, to position: TimeInterval) {
        guard isOn(), listening == nil,
              let chapter = audiobook.sortedChapters.current(at: position) else { return }
        let blocks = ((position - chapter.startTime) / HeardWords.block).rounded(.down)
        let end = chapter.startTime + blocks * HeardWords.block
        guard blocks > 0, end != listenedTo else { return }
        listenedTo = end
        guard canWrite, CreditsDetector.deviceIsWilling, let audio = audio(audiobook),
              let stretch = RecapPlan.stretch(of: Self.chapters(of: audiobook), upTo: end) else { return }
        listening = Task {
            defer { listening = nil }
            _ = try? await openEar(audio, false)(stretch.range)
        }
    }

    /// The app is on screen again: the notes the system would not let it write in the background are written now.
    func appOpened(with audiobook: AudiobookModel) async {
        guard isOn(), canWrite else { return }
        await catchUp(on: audiobook)
    }
}
