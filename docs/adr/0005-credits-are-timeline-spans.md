# Credits are spans on the timeline, found on the device from the transcript

Opening and closing credits are recorded as spans of an audiobook's timeline (start, end, kind), keyed by the audiobook, and synced through iCloud. They are not a flag on a chapter. Chapter titles cannot carry this: many audiobooks have none, or only numbers, and credits often sit inside a chapter or between two parts of a merged audiobook, far from either end. A span can be skipped wherever it is, survives a Merge by moving with its part, and applies to a streamed audiobook too, since skipping needs only the span.

Spans come from two places: the listener, who marks a chapter as credits, and detection, which reads the on-device transcript of the places credits are likely to be. Nothing leaves the device unless the listener chose their ChatGPT for it, and one device with the audio finds the spans for all.

The device looks first, by itself, in seconds: it goes by names and by phrases it knows, in English and French. When the listener picked ChatGPT to detect credits (ADR 0007), it is then asked once about the same words, and its answer corrects what the device found and adds to it. Before the book begins and after it has ended it is told to be bold: a dedication, an epigraph, a notice or acknowledgements are credits, a foreword, a prologue, an epilogue or an afterword are the book. Everywhere else it is told to leave out what it doubts. Where it says nothing, what the device was sure of stays: with ChatGPT, never fewer credits than without. In a chapter called credits, one line it points at is enough for the whole chapter. It only points at sentences. Where they start and end comes from the device, and so do the limits: credits are against the start or the end of a chapter or of the audiobook, and never longer than five minutes. Without an answer the device's own findings stay, and the Library says why.

## Considered options

- **Chapter titles.** Free and exact when a chapter is called "Closing Credits", and useless for everything else. Kept as a hint for where detection looks first, and taken at its word for one thing: a chapter called "Dedication", "Epigraph" or "Acknowledgements" in the first or last ten minutes, whose words sound like any others.
- **A flag on the chapter.** Model classes are shared between schema versions, so a chapter cannot gain a column; and a flag cannot describe credits inside a chapter.
- **Audio fingerprinting of repeated music.** Finds a jingle repeated across the parts of one audiobook and nothing else. Left for later.

## Consequences

- Only playback running into a span skips it. A span the listener seeks into, or goes back to after a skip, plays.
- Credits still count in an audiobook's length and progress.
- A span the listener rejects is kept, dismissed, so detection does not find it again.
- Two devices can record the same span before hearing of each other; where spans overlap, the listener's own wins, else the surer one.
- The Watch plays its own exported audio and does not skip.
