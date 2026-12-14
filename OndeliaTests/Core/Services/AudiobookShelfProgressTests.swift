import Foundation
import Testing
@testable import Isora

@Suite("AudiobookShelf progress")
struct AudiobookShelfProgressTests {
    @Test("A failed pull is retried, but at most every thirty seconds")
    func pullRetryIsThrottled() {
        let now = Date()
        #expect(AudiobookShelfService.isPullRetryDue(lastAttempt: nil, now: now))
        #expect(!AudiobookShelfService.isPullRetryDue(lastAttempt: now.addingTimeInterval(-10), now: now))
        #expect(AudiobookShelfService.isPullRetryDue(lastAttempt: now.addingTimeInterval(-30), now: now))
    }
}
