import Foundation

/// Works out what brings an audiobook's bookmarks on this device and on its server into step.
///
/// The server knows a bookmark by its time alone and keeps no trace of one that was removed. So
/// each device remembers what both sides last agreed on, and what the listener removed here:
/// without it, a bookmark only one side has could be new there or removed here.
enum BookmarkSync {
    struct Entry: Equatable, Sendable {
        var time: Double
        var title: String

        var second: Int { BookmarkSync.second(time) }
    }

    /// What this device remembers of an audiobook's bookmarks, by second.
    struct Memory: Codable, Equatable, Sendable {
        var agreed: [Int: String] = [:]
        /// Removed here and not yet on the server.
        var removed: Set<Int> = []
    }

    struct Plan: Equatable {
        var addHere: [Entry] = []
        var renameHere: [Int: String] = [:]
        var removeHere: Set<Int> = []
        /// New to the server, or under a new title.
        var send: [Entry] = []
        var removeThere: [Entry] = []
        /// What both sides have once all of this is done.
        var agreed: [Int: String] = [:]
    }

    /// Bookmarks are matched by whole second: other apps round the time they send.
    static func second(_ time: Double) -> Int {
        time.isFinite ? Int(min(max(time, 0), Double(Int32.max))) : 0
    }

    static func plan(here: [Entry], there: [Entry], memory: Memory) -> Plan {
        let here = Dictionary(here.map { ($0.second, $0) }) { first, _ in first }
        let there = Dictionary(there.map { ($0.second, $0) }) { first, _ in first }
        var plan = Plan()
        for second in Set(here.keys).union(there.keys).sorted() {
            let agreed = memory.agreed[second]
            switch (here[second], there[second]) {
            case let (mine?, theirs?):
                plan.agreed[second] = theirs.title
                guard mine.title != theirs.title else { continue }
                if theirs.title == agreed {
                    // Renamed here. At the server's own time, which is how it finds it.
                    plan.send.append(Entry(time: theirs.time, title: mine.title))
                    plan.agreed[second] = mine.title
                } else {
                    plan.renameHere[second] = theirs.title
                }
            case let (mine?, nil):
                if agreed != nil {
                    plan.removeHere.insert(second)
                } else {
                    plan.send.append(mine)
                    plan.agreed[second] = mine.title
                }
            case let (nil, theirs?):
                if memory.removed.contains(second) {
                    plan.removeThere.append(theirs)
                } else if agreed != nil {
                    // Gone from the Library but not by the listener's hand here: another device
                    // removed it and tells the server itself, or iCloud has yet to bring it.
                    plan.agreed[second] = agreed
                } else {
                    plan.addHere.append(theirs)
                    plan.agreed[second] = theirs.title
                }
            case (nil, nil):
                continue
            }
        }
        return plan
    }
}
