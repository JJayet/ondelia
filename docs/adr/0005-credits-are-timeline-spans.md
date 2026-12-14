# Credits are spans on the timeline, found on the device from the transcript

Opening and closing credits are recorded as spans of an audiobook's timeline (start, end, kind), keyed by the audiobook, and synced through iCloud. They are not a flag on a chapter. Chapter titles cannot carry this: many audiobooks have none, or only numbers, and credits often sit inside a chapter or between two parts of a merged audiobook, far from either end. A span can be skipped wherever it is, survives a Merge by moving with its part, and applies to a streamed audiobook too, since skipping needs only the span.

Spans come from two places: the listener, who marks a chapter as credits, and detection, which reads the on-device transcript of the places credits are likely to be. Nothing leaves the device, and one device with the audio finds the spans for all.

## Considered options

- **Chapter titles.** Free and exact when a chapter is called "Closing Credits", and useless for everything else. Kept only as a hint for where detection looks first.
- **A flag on the chapter.** Model classes are shared between schema versions, so a chapter cannot gain a column; and a flag cannot describe credits inside a chapter.
- **Audio fingerprinting of repeated music.** Finds a jingle repeated across the parts of one audiobook and nothing else. Left for later.

## Consequences

- Only playback running into a span skips it. A span the listener seeks into, or goes back to after a skip, plays.
- Credits still count in an audiobook's length and progress.
- A span the listener rejects is kept, dismissed, so detection does not find it again.
- Two devices can record the same span before hearing of each other; where spans overlap, the listener's own wins, else the surer one.
- The Watch plays its own exported audio and does not skip.
