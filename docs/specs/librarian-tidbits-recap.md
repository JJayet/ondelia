# Spec: the Librarian, tidbits, the recap and Want to Read (2.0, 2.1)

Status: in progress · 2026-12-28. See ADR 0007. Design: "iOS audiobook player design", sections 4 and 5 of
"Premiers pas et couleurs", 3 and 9 of "Toutes les tailles", all of "Autour du livre".

## Decisions taken

| Topic | Decision |
|---|---|
| Scope | Want to Read, ChatGPT, the Librarian, tidbits and the recap all ship in 2.0. |
| Who writes | This device by default, the listener's ChatGPT once connected. Settings say which. |
| Tidbits | Facts from Wikipedia, with the credit and a link to the article. Models pick and translate. With the listener's ChatGPT, also from the web, each with a link to its page. |
| Narrators | A page like the author's: their other audiobooks in the Library and on the servers, then Wikipedia when there is an article. |
| Characters | A page only when the character has an article of their own. |
| Spoilers | What tells the rest of the story stays folded until the audiobook is finished. "Show anyway" opens it. |
| Recap | Written from the transcript, chapter by chapter, never past the listener's position. |
| French | The app says "vous" throughout, also where the design of the tidbits says "tu". |

## Want to Read

A book the listener wants and does not have yet. It keeps why they wanted it and where the idea came from.

- `WantedBookModel` (synced): title, author, length, cover address, why, source, Hardcover ids, and once it arrived,
  the audiobook or server audiobook it arrived as.
- In step with the listener's Want to Read shelf on Hardcover when an account is linked: what is added or removed on
  one side is on the other. Kept on the devices otherwise. A book of that shelf already in the Library is not listed.
- Only a book this device has read on that very shelf can leave the list by leaving the shelf. Another account's shelf,
  or one read just before a book was put there, takes nothing away.
- **Arrival.** A wanted book leaves the list when it is imported, joins from a server, or appears on a shown server.
  It is presented once, at the top of the Library: Start, Play After, or Later. Gone from the server before that, or
  while the server is out, it is on the list again.
- **Doubt.** The same title by the same author, or the same Hardcover book, is it. Anything less is asked about once,
  and nothing changes before the answer: `BookLikeness`.
- **Seen.** Once presented or answered, a book is not brought up again, though it stays on the Hardcover shelf until
  the listener starts it: its record stays as long, and shows nowhere.

## ChatGPT

The listener signs in with their own account and the app uses their plan, as OpenAI lets
[open-source apps](https://developers.openai.com/siwc/token-sharing-open-source) that run on the user's device do.

- **Sign-in** (`ChatGPTAuth`): OAuth with PKCE and no client ID in the source. The installation registers itself the first
  time, and keeps the ID it is given. The only redirect OpenAI takes is `http://127.0.0.1:<port>/auth/callback`, so
  `LoopbackRedirect` answers there while the sheet is up, and sends it on to `ondelia://`, which closes it.
- **Session** (`ChatGPTAccount`): in the keychain of this device. A refresh token works once, so one renewal serves
  everyone who waits. Access taken back at OpenAI's signs out here; signing out here ends the session there.
- **One yes per use**: the Librarian, the recap and the credits each have their consent sheet, saying what goes and what stays. Going
  back to this device takes that yes back, also for the work under way. A new sign-in starts without a yes.
- **Asking** (`ChatGPTAPI`): the Responses API, streamed and with nothing stored. The model is the first the plan lists.
  JSON is asked for by schema and in words: when a model refuses the schema, the words are enough, and text that is not
  JSON is still what the Librarian says.
- **The plan is in sight**, as OpenAI asks: the first yes ends on "You're Using Your ChatGPT Plan", once per device, and
  "Using your ChatGPT plan · Manage Usage" stays in Settings, under who answers, while that is ChatGPT. OpenAI takes it
  by the field or by the choice of the model: by the field, it took the room of the conversation.
- **The logo** (`ChatGPTLogo`) is OpenAI's file, unaltered, on "Continue with ChatGPT" and in that first message. The
  button is black on a light page and white on a dark one, the two looks OpenAI allows.
- **At the plan's limit** the way to ChatGPT's settings comes first. Nothing falls back to this device in silence.

OpenAI documents this for open-source tools in general, not for iOS by name; paid apps have a waitlist of their own.

## The Librarian

- A conversation. It asks how the listener feels, reacts, and recommends one book at a time, with a reason.
- On this device: only audiobooks of the Library and of the shown servers, picked by number from a shortlist, so it
  cannot make one up. With ChatGPT: any book. One the listener has is offered as theirs; another goes to Want to Read.
- It never offers the audiobook playing, a finished one, or one already offered or refused in the conversation, nor
  another edition of these. The app checks it, whoever answered. Stopped within five minutes of its end counts as
  finished, and so does one its server says is, whoever played it. One finished and then deleted is still refused, from
  the listening log; ChatGPT is not told of those.
- A book the app cannot offer is not taken away in silence, under words that announce it: whoever answered is asked for
  another, once, without being told why.
- A series goes in order. On this device the shortlist sees to it. ChatGPT is told the series of each audiobook and its
  place in it, and to offer the first volume or the next one; the app does not refuse another, as the listener may know
  the ones before from elsewhere.
- ChatGPT is told of 400 audiobooks at most. Of a larger library: the last 150 heard, then what the app itself would
  offer for the words of the conversation. It knows that there are more, and one it names is still found to be theirs.
- **What it remembers**: tastes the listener stated, seven words at most, each shown as it is noted and removable. Never
  moods, health or private life: that is asked of the model and cannot be checked, so the page says what it is meant for
  and lets the listener drop the rest. On this device only.
- **Previous conversations**: the last fifty, on this device only and out of its backups, each removable. The app opens on
  a new one. Carried on, one goes to whoever answers like the one on screen. A conversation in which the listener was in
  distress is not kept, not even what was said before.
- **Settings > The Librarian** switches it off: no row in the Library, no tab, nothing sent. What it remembers is kept for
  when it comes back. The tidbits have their own switch, and keep ChatGPT if they had it.
- Someone who is not well gets no recommendation, but a word and, in France, the 3114. The app says it by itself. What
  they said is shown to no model later in the conversation, which is told to be gentle and not to push a book.

## Tidbits

- Off until the listener switches them on, from the audiobook's page. Settings > Appearance > Library turns them on and off
  again; off forgets what was found.
- Found through the author on Wikidata: a book counts only among what that person wrote, so a title alone never settles
  it. When the book is not known there, its author is, if another audiobook of theirs is. A doubt means no tidbits.
- Wikidata gives the author's books, the characters, their films and who plays them. A character needs an article of
  their own; real people do not count. Two at most, the best known first.
- Wikidata is asked which things there are, then what it knows of them. Both at once takes it a minute, and it gives up.
- Wikipedia gives the lines, in the listener's language, else in English and translated. Sections that tell the story
  are never read, and in a character's article nor is their life; except for their past, which stays folded until the
  end of the book.
- This device's model picks the lines, or ChatGPT when it answers for the Librarian, whose consent already covers the
  titles. It is given numbered sentences and says which ones each line comes from. A line with a number, or in the same
  language a name, that is not in them is dropped. Without either model there are names, films and books, and no lines.
- Narrators: the listener's other audiobooks they read come first, from the Library and the shown servers. Wikipedia
  adds lines when exactly one narrator by trade, or else one actor, bears the name.
- **On the web** (`TidbitSearch`): once ChatGPT answers for the Librarian, it searches after Wikipedia was read, in one
  question per audiobook. It adds up to eight lines in all on the book, two on its author and on each narrator when
  Wikipedia has none, the author's books when Wikidata has none, and what else each narrator reads: played when the
  listener has it, otherwise kept in Want to Read. Not characters: what the web says of them is mostly the story.
- It gives the address of the page each thing is on. OpenAI says which pages were opened, and what is on none of them is
  dropped. The site is named under each line, and links to the page.
- A plan that allows no search gives Wikipedia alone. At the plan's limit, it is asked again after an hour.
- Once the audiobook is finished, its page leads to "Now We Can Talk About It".
- Kept in a cache on this device, not synced. Looked up again after 90 days, or 14 when nothing was found.
- Sent: the title, the author and up to two narrators, by an app that names itself, as Wikimedia asks. ChatGPT also gets
  the lines Wikipedia gave, not to repeat them. The titles of other audiobooks are compared on this device.

## The recap

- **Settings > Navigation > Summary** turns it all on or off, on by default. Off, nothing is heard or written, and the
  audiobook's page says nothing of it.
- Offered after a pause of 3 or 7 days; 7 by default. Under Resume, about 30 seconds, then the audiobook goes on from
  where it was. A row of the audiobook's page opens the same page at any time, without the voice.
- Its page has four tabs. **Story**: the last five minutes, in brief, or in detail from the first chapter, in parts with a
  title; words light up with the voice, a tap on a sentence goes there, and each one leads to the chapter it comes from.
  **Plotlines**: see below. **Characters**: who they are, what they did, their last scene. **Chapters**: the notes, which
  open the audiobook at that chapter.
- **From the player**: a menu in its corner, and in "···" while reading along, where the small cover has the corner. I Lost
  Track first, then the story, the plotlines, the characters and a question. The page opens over the player; the questions
  do too, without the page, unless there is no note to answer from: the page is where they are written. The
  audiobook waits meanwhile and goes on when it closes, if it was playing: nobody reads one thing while hearing another.
- **I Lost Track** (`ChapterNotes+Lately`): the last five minutes in two to four sentences, said at once, then the audiobook
  goes on. No note is needed, only the words of those minutes. Also through Siri and Shortcuts.
- **An audiobook without chapters**, or whose chapters last over 90 minutes on average, is told in parts of half an hour
  (`RecapUnit`). They exist for the summary alone: the audiobook gets no chapters from it.
- The listener may ask a question about the story. The answer comes from the notes and from what was said: the passages
  that share the question's words, those of the chapters whose note does, then the last ones (`RecapPassage`), an hour
  of text at most with ChatGPT. It says which chapter, and says so when they do not tell. When the text of the two
  likeliest chapters is missing, up to 15 seconds are spent hearing them again.
- An answer leads to the passage it comes from: a minute of the audiobook at most, never past the listener, who keeps their
  place (`PassagePlayer`).
- From headphones, the lock screen or the player, the same page comes up over what is there. The audiobook goes on at the
  end, unless the listener is reading something else of the page.
- That an AI writes, and can make mistakes, is said in Settings, under who writes, and not over again on each page.
  VoiceOver reads an answer once it is whole.
- "Previously…" is the spoken recap, on the audiobook's page and the lock screen. Elsewhere, listeners read "Summary".
- It never tells what comes after the listener's place, the step back on resuming aside: gone back while it is
  written, they get another.
- What is heard is written down in blocks of five minutes (`HeardWords`), three at once whatever the number of chapters
  they belong to, one at a time in the background. They stay in the caches of this device, each word with its time: an
  interruption loses nothing, questions are answered from them, and the transcript shows them without hearing the
  chapter again. What the transcript hears serves the notes the same way.
- The chapter playing is heard every five minutes as it passes, for audiobooks on the device. A chapter is heard while
  the one before it is written.
- With ChatGPT, the recap and each part of the story are written from the chapters themselves, word for word
  (`RecapSource`): 400,000 characters at once, about seven hours, the last chapters first. The notes only tell what came
  before, and stand in for a chapter whose words are missing or do not fit, or when ChatGPT refuses the text. Words
  missing for the recap are heard again first, for up to 15 seconds. A part written before the words of its chapters
  were there is written again. Apple's model has no room for a chapter: it writes from the notes.
- A recap written by itself after each chapter ("Start on its own") reads an eighth of that: about an hour.
- The recap is said as it is written: first the last whole chapters, then, once heard and written, the part of the chapter
  under way. Sentences given are never changed. Cut short after its first ones, it ends there.
- `ChapterNoteModel` (synced): a few lines per chapter listened to. A chapter that failed says so and is left out.
- `NameFixModel` (synced): a name the transcript got wrong, put right everywhere in that audiobook, its transcript too.
  Without it, a name the transcript writes otherwise than the characters or the notes ("Hecla", "Hekla") takes their
  spelling when both sound the same (`StoryNames`).
- "Start on its own" plays it first from headphones, the car or the lock screen, as a track that can be skipped. Off by
  default.
- An audiobook already started has its past chapters prepared in one go, when the listener asks. The system keeps the app
  running for it, and shows how far it is in the Dynamic Island and on the Lock Screen (`ContinuedActivity`).

### Plotlines

- The questions the story raises and leaves open for a while: a mystery, a threat, a promise. Those still open come first,
  then those answered. One unfolds on what each chapter told of it, with the passage to listen to and a question to ask.
  What moved since the listener last looked is marked as new. The story ends on the ones still open.
- **Never ahead** (`PlotLedger`): the notes are read in order, ten at most at a time, and whoever writes is given what is
  open and the notes that follow. What was written is never written again, and a question keeps its first words: put any
  other way, it could tell what was learnt since. Gone back, the listener sees only what was found in the chapters behind
  them, and finds the rest again when they get there.
- **Nothing from memory**: a step that has little in common with the note on its chapter is dropped, and so is a name no
  note has. Twelve open ones are followed at once, those that moved last; past ten, one more comes up at a time.
- Kept in a cache on this device, not synced. They follow the notes, and are read again from the first note that changed.

### What is checked, and what is not

- The app keeps what comes after the listener from whoever writes. `QualityStageTests` holds it to that with a story whose
  end is on disk.
- What a model makes of what it is given is looked at on demand: `RecapQualityTests` and `LibrarianQualityTests` (see
  `QualityModel`) put questions meant to trip it, about what is not told yet, what never happened, and a classic it knows.
  To run before a release, and after a change to a prompt.

## Credits, through ChatGPT

- **Settings > Speed and Credits > Detect Credits** comes first; off, credits play like the rest and what is under it goes.
- **Who Detects Credits**, under it: this device by default. Once the listener picked ChatGPT, every
  scan ends with it: on import, at the first play, or asked for from the ⋯ menu. Audiobooks already scanned are not
  scanned again by themselves.
- The device finds credits as before, so the first ones are skipped at once, then ChatGPT is asked about all it heard
  (`ChatGPTCredits`): it corrects them and adds others, such as a dedication, an epigraph or a notice before the story. Where it says nothing, what the device was sure of stays. One question for most audiobooks, more when there are many short chapters.
- Sent: the title, the author, the narrator, the titles of the chapters heard, and the words heard at the start and end of
  the audiobook, in chapters named after credits, and in the first and last minute of the short ones.
- It answers with the numbers of the lines. The app sets the times, and drops what touches neither end of a chapter or
  lasts over five minutes.
- No answer: what the device found stays, and a line in the Library says why, with the way to ChatGPT's settings at the
  plan's limit.

## Storage (schema V9)

Three new entities, `WantedBookModel`, `ChapterNoteModel` and `NameFixModel`; nothing released changes. They must be
deployed to the CloudKit production schema before a release that contains them.

## Order of work

1. Storage and Want to Read.
2. ChatGPT.
3. The Librarian.
4. Tidbits.
5. The recap.
6. Release notes, What's New, version 2.0.0.
7. 2.1.0: plotlines, the last five minutes, the summary from the player, audiobooks without chapters, passages.
