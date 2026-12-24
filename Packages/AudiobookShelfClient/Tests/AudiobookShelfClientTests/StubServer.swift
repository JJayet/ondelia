import Foundation
import NetworkSupport
import Synchronization

/// A made-up server: answers the requests to its own host from a closure and remembers them.
///
/// Each has a host of its own, so suites run beside each other without seeing the other's
/// requests. The app's tests compile this file too. Use it around the code under test:
///
///     let stub = StubServer { request in .init(status: 200, body: "{}") }
///     try await stub.run { try await AudiobookShelfAPI.libraries(server: stub.url, token: "t") }
final class StubServer: Sendable {
    struct Answer: Sendable {
        var status = 200
        var body = ""
        var headers: [String: String] = [:]
        /// Set to fail as if the server did not answer.
        var error: URLError.Code?
    }

    typealias Handler = @Sendable (URLRequest) -> Answer

    let url: URL
    private let host: String
    private let session: URLSession

    init(_ handler: @escaping Handler) {
        host = "stub-\(UUID().uuidString.lowercased()).test"
        url = URL(string: "https://\(host)") ?? URL(filePath: "/")
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        session = URLSession(configuration: configuration)
        StubProtocol.servers.withLock { $0[host] = .init(handler: handler) }
    }

    deinit {
        let host = host
        StubProtocol.servers.withLock { $0[host] = nil }
    }

    /// Everything asked so far, oldest first.
    var requests: [URLRequest] {
        StubProtocol.servers.withLock { $0[host]?.requests ?? [] }
    }

    /// The paths asked so far, oldest first.
    var paths: [String] { requests.compactMap { $0.url?.path() } }

    @discardableResult
    func run<T>(
        isolation: isolated (any Actor)? = #isolation,
        _ operation: () async throws -> T
    ) async rethrows -> T {
        try await HTTPSession.$current.withValue(session, operation: operation, isolation: isolation)
    }
}

private final class StubProtocol: URLProtocol {
    struct Entry: Sendable {
        let handler: StubServer.Handler
        var requests: [URLRequest] = []
    }

    static let servers = Mutex<[String: Entry]>([:])

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url, let host = url.host() else { return }
        let request = request
        let handler = Self.servers.withLock { servers -> StubServer.Handler? in
            servers[host]?.requests.append(request)
            return servers[host]?.handler
        }
        let answer = handler?(request) ?? StubServer.Answer(error: .cannotFindHost)
        guard answer.error == nil,
              let response = HTTPURLResponse(url: url, statusCode: answer.status, httpVersion: "HTTP/1.1", headerFields: answer.headers)
        else {
            client?.urlProtocol(self, didFailWithError: URLError(answer.error ?? .badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(answer.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
