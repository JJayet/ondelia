import Foundation

/// A move made with the Crown, and the way back from it: a sleeve turns it too.
struct CrownJump: Equatable {
    /// Shorter, it is done again by hand.
    static let minimum: TimeInterval = 10
    /// How long the way back is offered.
    static let lifetime = Duration.seconds(60)

    let origin: TimeInterval
    /// Where it ended, so that one more turn is one more jump.
    let target: TimeInterval

    /// Nil when there is nothing to undo. Several turns in a row are one jump, from where `earlier` started.
    init?(from origin: TimeInterval, to target: TimeInterval, after earlier: CrownJump? = nil) {
        let start = earlier?.origin ?? origin
        guard abs(target - start) >= Self.minimum else { return nil }
        (self.origin, self.target) = (start, target)
    }
}
