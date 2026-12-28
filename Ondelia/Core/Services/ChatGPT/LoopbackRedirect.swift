import Foundation
import Network

/// OpenAI sends a sign-in back to an address on the device itself and to no other, so while the sign-in
/// sheet is up the app answers there. All it does is send the sheet on to the app's own scheme, with what
/// OpenAI added, and that closes the sheet.
@MainActor
final class LoopbackRedirect {
    nonisolated static let path = "/auth/callback"
    /// The port OpenAI's own tools use; another one will do when it is taken.
    private static let usualPort: UInt16 = 1455

    private var listener: NWListener?
    private var watching: Task<Void, Never>?

    /// The port it answers on.
    func open() async throws -> UInt16 {
        do {
            return try await listen(on: Self.usualPort)
        } catch {
            return try await listen(on: 0)
        }
    }

    func close() {
        watching?.cancel()
        listener?.cancel()
        listener = nil
    }

    private func listen(on port: UInt16) async throws -> UInt16 {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: NWEndpoint.Port(rawValue: port) ?? .any)
        parameters.allowLocalEndpointReuse = true
        let listener = try NWListener(using: parameters)
        let (states, changes) = AsyncStream<Bool>.makeStream()
        listener.stateUpdateHandler = { state in
            switch state {
            case .ready:
                changes.yield(true)
            case .waiting, .failed, .cancelled:
                changes.yield(false)
                changes.finish()
            default:
                break
            }
        }
        listener.newConnectionHandler = { Self.answer($0) }
        listener.start(queue: .global(qos: .userInitiated))
        var isReady = false
        for await state in states {
            isReady = state
            break
        }
        guard isReady, !Task.isCancelled, let answered = listener.port?.rawValue else {
            listener.cancel()
            throw URLError(.cannotConnectToHost)
        }
        self.listener = listener
        // The listener went to fetch a code in another app, and iOS took the port back: the page still has
        // this address to come back to.
        watching = Task { [weak self] in
            for await isUp in states where !isUp {
                guard !Task.isCancelled else { return }
                _ = try? await self?.listen(on: answered)
                return
            }
        }
        return answered
    }

    nonisolated private static func answer(_ connection: NWConnection) {
        connection.start(queue: .global(qos: .userInitiated))
        connection.receive(minimumIncompleteLength: 1, maximumLength: 32_768) { data, _, _, _ in
            let reply = Self.reply(to: String(decoding: data ?? Data(), as: UTF8.self))
            connection.send(content: Data(reply.utf8), completion: .contentProcessed { _ in connection.cancel() })
        }
    }

    /// "GET /auth/callback?code=… HTTP/1.1" is sent on to "ondelia://oauth/chatgpt/callback?code=…".
    nonisolated static func reply(to request: String) -> String {
        let words = request.prefix { !$0.isNewline }.split(separator: " ")
        guard words.count == 3, words[0] == "GET", words[1] == path || words[1].hasPrefix(path + "?") else {
            return "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
        }
        return "HTTP/1.1 302 Found\r\nLocation: \(ChatGPTAccount.callbackScheme)://oauth/chatgpt/callback"
            + "\(words[1].dropFirst(path.count))\r\nCache-Control: no-store\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
    }
}
