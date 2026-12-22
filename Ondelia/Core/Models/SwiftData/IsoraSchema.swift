import Foundation
import SwiftData

/// Version 1 of the store: the shape that shipped before versioning existed.
///
/// Up to version 7 every version lists the same classes, frozen in `ModelsV7`: they only ever
/// gained entities.
enum IsoraSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            ModelsV7.AudiobookModel.self,
            ModelsV7.BookmarkModel.self,
            ModelsV7.ChapterModel.self,
            ModelsV7.ChapterTranscriptionModel.self,
            ModelsV7.CollectionModel.self
        ]
    }
}

/// Version 2 adds the listening log. Nothing else changes, so the migration is lightweight.
enum IsoraSchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }

    static var models: [any PersistentModel.Type] {
        IsoraSchemaV1.models + [ModelsV7.ListeningSessionModel.self]
    }
}

/// Version 3 adds windowed transcripts as a new entity.
enum IsoraSchemaV3: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(3, 0, 0) }

    static var models: [any PersistentModel.Type] {
        IsoraSchemaV2.models + [ModelsV7.TranscriptWindowModel.self]
    }
}

/// Version 4 adds the link from a book to the AudiobookShelf item it was downloaded from.
enum IsoraSchemaV4: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(4, 0, 0) }

    static var models: [any PersistentModel.Type] {
        IsoraSchemaV3.models + [ModelsV7.AudiobookShelfLinkModel.self]
    }
}

/// Version 5 records which Hardcover reads a Finish closed.
enum IsoraSchemaV5: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(5, 0, 0) }

    static var models: [any PersistentModel.Type] {
        IsoraSchemaV4.models + [ModelsV7.HardcoverClosedReadModel.self]
    }
}

/// Version 6 records which AudiobookShelf server an item lives on and what the listener hid.
enum IsoraSchemaV6: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(6, 0, 0) }

    static var models: [any PersistentModel.Type] {
        IsoraSchemaV5.models + [ModelsV7.AudiobookShelfItemServerModel.self, ModelsV7.HiddenServerEntryModel.self]
    }
}

/// Version 7 adds opening and closing credits: the spans on an audiobook's timeline and the
/// record that it was scanned for them.
enum IsoraSchemaV7: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(7, 0, 0) }

    static var models: [any PersistentModel.Type] {
        IsoraSchemaV6.models + [ModelsV7.CreditsSpanModel.self, ModelsV7.CreditsScanModel.self]
    }
}

/// Version 8 records where in the audiobook each listening session began and ended, and indexes
/// what is looked up by id. The first version made of the app's own classes: before one of them
/// changes again, freeze it (see `ModelsV7`).
enum IsoraSchemaV8: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(8, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            AudiobookModel.self,
            BookmarkModel.self,
            ChapterModel.self,
            ChapterTranscriptionModel.self,
            CollectionModel.self,
            ListeningSessionModel.self,
            TranscriptWindowModel.self,
            AudiobookShelfLinkModel.self,
            HardcoverClosedReadModel.self,
            AudiobookShelfItemServerModel.self,
            HiddenServerEntryModel.self,
            CreditsSpanModel.self,
            CreditsScanModel.self
        ]
    }
}

/// The schema every store (phone, watch, tests) is built from.
typealias IsoraCurrentSchema = IsoraSchemaV8

enum IsoraMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [IsoraSchemaV1.self, IsoraSchemaV2.self, IsoraSchemaV3.self, IsoraSchemaV4.self, IsoraSchemaV5.self,
         IsoraSchemaV6.self, IsoraSchemaV7.self, IsoraSchemaV8.self]
    }
    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: IsoraSchemaV1.self, toVersion: IsoraSchemaV2.self),
            .lightweight(fromVersion: IsoraSchemaV2.self, toVersion: IsoraSchemaV3.self),
            .lightweight(fromVersion: IsoraSchemaV3.self, toVersion: IsoraSchemaV4.self),
            .lightweight(fromVersion: IsoraSchemaV4.self, toVersion: IsoraSchemaV5.self),
            .lightweight(fromVersion: IsoraSchemaV5.self, toVersion: IsoraSchemaV6.self),
            .lightweight(fromVersion: IsoraSchemaV6.self, toVersion: IsoraSchemaV7.self),
            .lightweight(fromVersion: IsoraSchemaV7.self, toVersion: IsoraSchemaV8.self)
        ]
    }
}
