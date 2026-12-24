import Foundation
import SwiftData

/// Which AudiobookShelf server an item lives on, by the server's `AudiobookShelfAccount.id`.
///
/// Written beside every link; links made before several servers
/// existed get one at launch, pointing at the first server (`backfillItemServers`). Two devices
/// writing the same pair is harmless: readers take any match. CloudKit-compatible: defaults on all.
@Model
public final class AudiobookShelfItemServerModel {
    #Index<AudiobookShelfItemServerModel>([\.itemID])

    public var itemID: String = ""
    public var serverID: String = ""

    public init(itemID: String, serverID: String) {
        self.itemID = itemID
        self.serverID = serverID
    }
}
