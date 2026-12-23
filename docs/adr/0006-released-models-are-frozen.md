# Released model classes are frozen

A store is recognised by the hash of every entity in it. Schema versions 1 to 7 listed the classes the app uses, so no released entity could change: every addition became an entity of its own, joined by an id. From version 8 the classes of the last released version are copied into a frozen namespace (`ModelsV7`), the older versions list the copies, and the app's own classes can gain a property in a new version.

Before changing a model class (`Packages/LibraryModels`): if its version was released, freeze a copy, point that version at the copy, and add a version with a lightweight stage. `SchemaMigrationTests` pins the frozen hashes and opens an old store.

What version 8 left alone, because devices on different app versions share one iCloud library:

- **Links, spans and scans stay joined by id** rather than becoming relationships. A device on an earlier version writes rows without the relationship, and iCloud brings them here.
- **The position stays on the audiobook's record.** A small playback record would make each save cheaper, but an earlier version reads and writes the position on the audiobook: the two would stop following each other.

iCloud's production schema must be given the new fields (CloudKit Console, "Deploy Schema Changes") before a version that adds any is released.
