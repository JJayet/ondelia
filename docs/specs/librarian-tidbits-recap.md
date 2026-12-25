# Spec: the Librarian, tidbits, the recap and Want to Read (3.0)

Status: in progress · 2026-12-25. See ADR 0007. Design: "iOS audiobook player design", sections 4 and 5 of
"Premiers pas et couleurs", 3 and 9 of "Toutes les tailles", all of "Autour du livre".

## Decisions taken

| Topic | Decision |
|---|---|
| Scope | Want to Read, ChatGPT, the Librarian, tidbits and the recap all ship in 3.0. |
| Who writes | This device by default, the listener's ChatGPT once connected. Settings say which. |
| Tidbits | Facts from Wikipedia only, with the credit and a link to the article. Models pick and translate. |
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
- **Arrival.** A wanted book leaves the list when it is imported, joins from a server, or appears on a shown server.
  It is presented once, at the top of the Library: Start, Play After, or Later.
- **Doubt.** The same title by the same author, or the same Hardcover book, is it. Anything less is asked about once,
  and nothing changes before the answer: `BookLikeness`.

## ChatGPT

The listener signs in with their own account and the app uses their plan, as OpenAI allows open-source apps that run on
the user's device. To be completed from OpenAI's documentation: the sign-in, the models, the errors.

## The Librarian

- A conversation. It asks how the listener feels, reacts, and recommends one book at a time, with a reason.
- On this device: only audiobooks of the Library and of the shown servers, picked by number from a shortlist, so it
  cannot make one up. With ChatGPT: any book. One the listener has is offered as theirs; another goes to Want to Read.
- It never offers the audiobook playing, a finished one, or one already offered or refused in the conversation.
- **What it remembers**: tastes the listener stated, seven words at most, each shown as it is noted and removable. Never
  moods, health or private life. On this device only.
- Someone who is not well gets no recommendation, but a word and, in France, the 3114.

## Tidbits

- Off until the listener switches them on, from the audiobook's page. Settings turn them off again.
- The article is found by title and author through Wikidata, then checked: it must be a book by that author. A doubt
  means no tidbits.
- In the listener's language, else in English and translated on the device.
- Kept in a cache on this device, not synced.

## The recap

- Offered after a pause of 3 or 7 days, or never; 7 by default. Under Resume, about 30 seconds, then the audiobook goes
  on from where it was.
- `ChapterNoteModel` (synced): a few lines per chapter listened to. A chapter that failed says so and is left out.
- `NameFixModel` (synced): a name the transcript got wrong, put right everywhere in that audiobook.
- "Start on its own" plays it first from headphones, the car or the lock screen, as a track that can be skipped. Off by
  default.
- An audiobook already started has its past chapters prepared in one go, when the listener asks.

## Storage (schema V9)

Three new entities, `WantedBookModel`, `ChapterNoteModel` and `NameFixModel`; nothing released changes. They must be
deployed to the CloudKit production schema before a release that contains them.

## Order of work

1. Storage and Want to Read.
2. ChatGPT.
3. The Librarian.
4. Tidbits.
5. The recap.
6. Release notes, What's New, version 3.0.0.
