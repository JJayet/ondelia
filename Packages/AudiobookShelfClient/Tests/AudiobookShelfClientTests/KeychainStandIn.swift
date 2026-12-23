import Testing
@testable import NetworkSupport

/// Gives each test an empty keychain of its own: `swift test` has none it may write to.
struct KeychainStandIn: SuiteTrait, TestTrait, TestScoping {
    var isRecursive: Bool { true }

    func provideScope(
        for test: Test,
        testCase: Test.Case?,
        performing function: @concurrent @Sendable () async throws -> Void
    ) async throws {
        try await Keychain.$standIn.withValue(.init()) { try await function() }
    }
}

extension Trait where Self == KeychainStandIn {
    static var keychainStandIn: Self { Self() }
}
