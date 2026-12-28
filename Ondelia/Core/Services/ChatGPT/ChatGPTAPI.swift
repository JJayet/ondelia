import Foundation
import NetworkSupport

/// Why ChatGPT gave no answer.
enum ChatGPTFailure: Error, Equatable {
    /// Nobody is signed in, or the sign-in no longer holds.
    case signedOut
    /// The listener has not said yes to this, or took it back: nothing was sent.
    case withdrawn
    /// The plan has nothing left for now, or for this app.
    case limitReached
    /// This account cannot share its plan.
    case notEligible
    /// OpenAI cannot answer right now.
    case busy
    case refused
    case offline
    case unreadable
    /// Something in the request that this plan or model does not do.
    case unsupported

    var message: String {
        switch self {
        case .signedOut:
            NSLocalizedString("ChatGPT no longer recognizes you. Connect it again.", comment: "The Librarian cannot answer")
        case .limitReached:
            NSLocalizedString("Your ChatGPT plan has reached its limit for now.", comment: "The Librarian cannot answer")
        case .notEligible:
            NSLocalizedString("This ChatGPT account cannot be used in other apps.", comment: "ChatGPT cannot answer: the account's plan does not allow it")
        case .busy:
            NSLocalizedString("ChatGPT is busy. Try again in a while.", comment: "ChatGPT cannot answer")
        case .refused:
            NSLocalizedString("I can’t answer that one. Try saying it another way.", comment: "The Librarian cannot answer")
        case .offline:
            NSLocalizedString("The answer did not arrive. Check your connection.", comment: "The Librarian cannot answer")
        case .unreadable, .unsupported, .withdrawn:
            NSLocalizedString("The answer came back incomplete.", comment: "The Librarian cannot answer")
        }
    }
}

/// OpenAI's Responses API, with the little of it that the listener's own plan can pay for.
///
/// https://developers.openai.com/siwc/token-sharing-open-source/models-and-inference
enum ChatGPTAPI {
    static let baseURL = URL(string: "https://api.openai.com/v1")!

    struct Message: Equatable, Sendable {
        enum Role: String, Sendable { case user, assistant }
        let role: Role
        let text: String
    }

    /// A JSON Schema the answer has to follow.
    struct Schema: Sendable {
        let name: String
        let json: String
    }

    struct Question: Sendable {
        let instructions: String
        let messages: [Message]
        var schema: Schema?
        /// Whether it looks on the web before it answers. Not every plan lets it.
        var searches = false
        /// Off, the request only holds what every model takes.
        var isShaped = true
    }

    struct Reply: Equatable, Sendable {
        let text: String
        /// The pages it found or cited on the way, when it was to search.
        var pages: [URL] = []
    }

    /// The models the plan offers, in OpenAI's own order.
    static func models(token: String) async throws -> [String] {
        struct Listing: Decodable {
            struct Model: Decodable {
                let slug: String
                let visibility: String?
            }
            let models: [Model]
        }
        var request = URLRequest(url: baseURL.appending(path: "models"), timeoutInterval: 30)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await HTTPSession.current.data(for: request)
        try check(response) { data }
        guard let listing = try? JSONDecoder().decode(Listing.self, from: data) else { throw ChatGPTFailure.unreadable }
        return listing.models.filter { $0.visibility == "list" }.map(\.slug)
    }

    /// The whole answer, once it is written. It always comes as a stream: a plan allows nothing else. `soFar` gets
    /// all there is each time more is written.
    static func reply(
        to question: Question, model: String, token: String, soFar: RecapMind.SoFar? = nil
    ) async throws -> Reply {
        let (bytes, response) = try await HTTPSession.current.bytes(for: request(question, model: model, token: token))
        if (response as? HTTPURLResponse)?.statusCode != 200 {
            var body = Data()
            for try await byte in bytes.prefix(65_536) { body.append(byte) }
            try check(response) { body }
        }
        var reader = Reader()
        for try await line in bytes.lines {
            let length = reader.text.utf8.count
            if try reader.read(line) { break }
            if let soFar, reader.text.utf8.count > length { await soFar(reader.text) }
        }
        return try reader.reply()
    }

    static func request(_ question: Question, model: String, token: String) throws -> URLRequest {
        var body: [String: Any] = [
            "model": model,
            "instructions": question.instructions,
            "input": question.messages.map { message -> [String: Any] in
                let type = message.role == .user ? "input_text" : "output_text"
                return ["role": message.role.rawValue, "content": [["type": type, "text": message.text]]]
            },
            // Nothing is kept there once it is answered.
            "store": false,
            "stream": true
        ]
        if question.searches {
            body["tools"] = [["type": "web_search"]]
            // Every page it looked at, and not only those it chose to cite.
            if question.isShaped { body["include"] = ["web_search_call.action.sources"] }
        }
        if question.isShaped {
            // Recommending a book takes no long thinking, and somebody waits.
            body["reasoning"] = ["effort": "low"]
            if let schema = question.schema {
                body["text"] = ["format": [
                    "type": "json_schema", "name": schema.name, "strict": true,
                    "schema": try JSONSerialization.jsonObject(with: Data(schema.json.utf8))
                ] as [String: Any]]
            }
        }
        var request = URLRequest(url: baseURL.appending(path: "responses"), timeoutInterval: 90)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    // MARK: - Failures

    private static func check(_ response: URLResponse, body: () -> Data) throws {
        guard let status = (response as? HTTPURLResponse)?.statusCode, status != 200 else { return }
        let code = errorCode(in: body())
        Log.chatGPT.error("OpenAI returned \(status, privacy: .public): \(code ?? "no code", privacy: .public)")
        throw failure(status: status, code: code)
    }

    /// {"error": {"code": "…"}}, or {"error": "…"} from the sign-in.
    static func errorCode(in body: Data) -> String? {
        struct Reply: Decodable {
            struct Detail: Decodable { let code: String? }
            let code: String?

            enum CodingKeys: String, CodingKey { case error }

            init(from decoder: any Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                code = if let text = try? container.decode(String.self, forKey: .error) {
                    text
                } else {
                    try container.decode(Detail.self, forKey: .error).code
                }
            }
        }
        return (try? JSONDecoder().decode(Reply.self, from: body))?.code
    }

    static func failure(status: Int, code: String?) -> ChatGPTFailure {
        switch code {
        case "subscription_sharing_usage_limit_exceeded": return .limitReached
        case "subscription_sharing_user_not_eligible": return .notEligible
        case "subscription_sharing_invalid_user": return .signedOut
        case "subscription_sharing_unsupported_capability": return .unsupported
        case "context_length_exceeded": return .unreadable
        default: break
        }
        switch status {
        case 401: return .signedOut
        case 403: return .notEligible
        case 400, 404, 422: return .unsupported
        case 408, 429, 500...: return .busy
        default: return .unreadable
        }
    }

    // MARK: - Reading the stream

    /// Puts an answer together out of the lines of its stream.
    struct Reader {
        private struct Event: Decodable {
            struct Page: Decodable { let url: String? }
            /// A search, among other things.
            struct Item: Decodable {
                struct Action: Decodable {
                    let url: String?
                    let sources: [Page]?
                }
                let action: Action?
            }
            struct Response: Decodable {
                struct Detail: Decodable {
                    let code: String?
                    let reason: String?
                }
                let error: Detail?
                let incompleteDetails: Detail?

                enum CodingKeys: String, CodingKey {
                    case error
                    case incompleteDetails = "incomplete_details"
                }
            }
            let type: String
            let delta: String?
            let code: String?
            let response: Response?
            let item: Item?
            let annotation: Page?
        }

        private(set) var text = ""
        private var pages: [URL] = []
        private var isRefusal = false
        private var isComplete = false

        /// True once the answer is whole.
        mutating func read(_ line: String) throws -> Bool {
            guard line.hasPrefix("data:"),
                  let event = try? JSONDecoder().decode(Event.self, from: Data(line.dropFirst(5).utf8))
            else { return false }
            switch event.type {
            case "response.output_text.delta":
                text += event.delta ?? ""
            case "response.output_item.done":
                note([event.item?.action?.url] + (event.item?.action?.sources ?? []).map(\.url))
            case "response.output_text.annotation.added":
                note([event.annotation?.url])
            case "response.refusal.delta":
                isRefusal = true
            case "response.completed":
                isComplete = true
            case "response.incomplete":
                throw event.response?.incompleteDetails?.reason == "content_filter" ? ChatGPTFailure.refused : .unreadable
            case "response.failed", "error":
                // It had begun to answer: without a code that says otherwise, it is on their side.
                throw ChatGPTAPI.failure(status: 500, code: event.response?.error?.code ?? event.code)
            default:
                break
            }
            return isComplete
        }

        private mutating func note(_ addresses: [String?]) {
            for page in addresses.compactMap({ $0.flatMap { URL(string: $0) } }) where !pages.contains(page) { pages.append(page) }
        }

        func reply() throws -> Reply {
            guard isComplete else { throw ChatGPTFailure.offline }
            guard !text.isEmpty else { throw isRefusal ? ChatGPTFailure.refused : .unreadable }
            return Reply(text: text, pages: pages)
        }
    }
}
