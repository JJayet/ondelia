import Testing

/// Holds whoever comes until it is opened.
@MainActor
final class Gate {
    private(set) var isReached = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var isOpen = false

    func pass() async {
        isReached = true
        guard !isOpen else { return }
        await withCheckedContinuation { waiting.append($0) }
    }

    func open() {
        isOpen = true
        for one in waiting { one.resume() }
        waiting = []
    }

    func reached() async throws {
        for _ in 0..<500 where !isReached { try await Task.sleep(for: .milliseconds(10)) }
        try #require(isReached)
    }
}
