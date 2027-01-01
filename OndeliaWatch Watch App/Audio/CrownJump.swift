import Foundation

/// A move made with the Crown, and the way back from it: a sleeve turns it too.
struct CrownJump: Equatable, Identifiable {
    /// Shorter, it is done again by hand.
    static let minimum: TimeInterval = 10
    /// How long the way back is offered.
    static let lifetime = Duration.seconds(60)

    /// One more turn is one more jump, even back to the same place.
    let id = UUID()
    let origin: TimeInterval

    /// Nil when there is nothing to undo. Several turns in a row are one jump, from where `earlier` started.
    init?(from origin: TimeInterval, to target: TimeInterval, after earlier: CrownJump? = nil) {
        let start = earlier?.origin ?? origin
        guard abs(target - start) >= Self.minimum else { return nil }
        self.origin = start
    }
}
