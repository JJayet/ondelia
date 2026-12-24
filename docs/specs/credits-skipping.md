# Spec: opening and closing credits, detected and skipped

Status: Phase 1 in progress · 2026-12-13. See ADR 0005.

## Decisions taken

| Topic | Decision |
|---|---|
| Terms | "Opening credits" and "Closing credits"; never intro or outro. |
| What counts | Publisher announcement, spoken title/author/narrator, production and copyright lines, the music around them. Never a prologue, foreword, introduction, epilogue or afterword. |
| Next-book previews | Not credits in this version. |
| Where | Anywhere on the timeline, not only at the audiobook's two ends: a merged audiobook has credits between its parts. |
| Default | A Skip button in the player. Skipping automatically is opt-in: a wrong skip costs story. |
| Chapter skips | When skipping automatically, next and previous chapter step over chapters that are nothing but credits. Tapping one in the list plays it. |
| When detection runs | When an audiobook with audio on the device is first played, and from a "Detect credits" action. Not for the whole Library at import. |
| Detection source | The on-device transcript. Chapter titles are only a hint for where to look first. |
| Watch | Does not skip in this version. |
| Length and progress | Credits still count in duration, progress and statistics. |

## Storage (schema V7)

- `CreditsSpanModel`: audiobook id, start, end, kind, source (detected or listener), confidence,
  dismissed, detector version. Keyed by audiobook id, no relationship.
- `CreditsScanModel`: audiobook id, detector version, language, date. Written by detection so a
  second device does not scan again.
- Both sync. The two record types must be deployed to the CloudKit production schema before a
  release that contains them.
- Deleted with the audiobook; moved onto the merged timeline by a Merge; kept on Relink.
- `CreditsStore` holds each audiobook's spans in memory; overlapping records resolve to the
  listener's own, else the surer one.

## Skipping

`CreditsSkip.decision` is pure and decides from the previous and current positions of one
playback tick (`AudiobookPlayer.onTick`).

- Skips when playback runs into a span, or is resumed at its start.
- A tick that sees a span coming before the next one schedules the jump for right before its
  start, and the jump is silent until it lands, so none of the credits is heard.
- Does not skip after a seek into a span, an undo of a skip, or when an end-of-chapter sleep
  timer is stopping there.
- Runs on through spans that follow at once (closing credits, then the next part's opening ones).
- Credits that run to the end of the audiobook stop just short of it, so the player reaches its
  end and records the Finish itself.
- The skip is offered back through the existing undo row.
- Smart rewind never goes back into credits already passed.

## Phases

1. **Foundation** (this branch): schema V7, `CreditsStore`, the skip engine with tests, the
   Credits setting, marking a chapter as credits in the chapter list, the Skip row and undo label
   in the player, chapter skips stepping over credits.
2. **Spike**: a debug action that scans one audiobook and logs recognition speed, whether
   analysis keeps running in the background during playback, and battery. Sets the caps below.
   Built: Settings → Debug → "Scan the playing audiobook for credits" (debug builds). Play a
   downloaded audiobook, start the scan, lock the screen, and read the report in the same place
   afterwards. It saves no spans. The candidate windows (`CreditsCandidates`) and the classifier
   (`CreditsClassifier`, with tests) it runs are the Phase 3 ones.
   First run (iPhone, a 16.5 h single-file audiobook, 75 chapters, foreground): 80 times
   faster than real time, 30 minutes of audio in 22 seconds, no battery or heat to speak of.
   Speed is not the constraint; the cap can be hours of audio. The classifier found every
   credits chapter but only its two ends, because a cast list read aloud sounds like narration.
   Hence: a chapter titled like credits is taken whole once its words agree (title and words,
   never the title alone).
   Second run, with titles as corroboration: twelve spans, one per credits chapter, each on its
   chapter's bounds, none on the in-story commercials. 69 minutes of audio in 54 seconds.
3. **Detection**: a background lane in `SpeechTranscriptionManager` that the transcript view
   pre-empts; candidates; the classifier with transcript fixtures; scheduling; "Detect credits".
   Built (`CreditsDetector`): one scan per audiobook, of every candidate stretch, starting at
   the playhead; when the audiobook is imported (added in the last ten minutes) or first
   played. Spans are saved stretch by stretch; a span found under the playhead in its first 30
   seconds is skipped at once. A finished scan is recorded and synced; an interrupted one is
   simply run again. Settings → Speed and Credits → "Detect credits" (on by default), and "Detect
   credits" in an audiobook's menu to run it again. Detections below 0.8 are saved but neither
   shown nor skipped until the review sheet exists. Not built yet: repetition as evidence,
   more languages in the phrase list.
4. **Polish**: a review sheet listing every span of an audiobook; a tip; the release notes.
5. **Later**: the on-device language model as a second classifier; audio fingerprinting for
   repeated jingles; the Watch.

## Detection (Phase 3 design)

- **Candidates**: the first 2 and last 3 minutes of the audiobook; every chapter of 5 minutes or
  less, in full; chapters whose title hints at credits, first. A cap on audio analysed per
  audiobook, set by the spike.
- **Classifier** (pure, on transcript text and word timings): credit phrases in English and
  French; a fuzzy match of the audiobook's own title, author and narrator; gaps of several
  seconds with no words at an edge, counted only beside other evidence. A span grows inward from
  an edge and stops at 20 seconds of ordinary narration; a chapter at least 70% credits snaps to
  its bounds; a span over 5 minutes is rejected. Only high confidence is skipped; low confidence
  is a suggestion.
- **Running it**: detection transcripts are not written to the transcript cache. No prompt and no
  language download. Not in Low Power Mode or when the device is hot.
- **Language** (`SpokenLanguage`): the listener's choice, else the one heard in the audio, found
  once per audiobook and shared with the transcript. Twenty seconds of narration are recognised
  in each likely language (the file's tag, the titles' language, the device's languages, then any
  other one installed); confidence, and how much the text reads like that language, pick the
  winner. Heard in none of the installed ones, the audiobook is not scanned, nor recorded as
  scanned.

## Known gaps in Phase 1

- The Skip row and the "Skipped … · Back to" label are in the compact player only; the wide
  layout (iPad, Mac) skips automatically but shows neither.
- Credits inside a chapter cannot be marked by hand; the chapter list marks whole chapters.
- A skip forward button that lands in the middle of credits plays the rest of them.
