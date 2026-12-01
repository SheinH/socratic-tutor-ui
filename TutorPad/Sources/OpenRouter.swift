import Foundation

/// OpenAI-style chat message, as OpenRouter takes and returns it. `parts` is for messages
/// with images (sent as a `content` array); saved history only ever uses plain `content`.
struct APIMessage: Codable, Equatable {
    var role: String                 // system | user | assistant
    var content: String?
    var parts: [Part]? = nil

    struct Part: Codable, Equatable {
        var type: String             // text | image_url
        var text: String?
        var imageURL: ImageURL?
        struct ImageURL: Codable, Equatable { var url: String }
        enum CodingKeys: String, CodingKey { case type, text; case imageURL = "image_url" }

        static func text(_ s: String) -> Part { Part(type: "text", text: s) }
        static func jpeg(_ data: Data) -> Part {
            Part(type: "image_url", imageURL: .init(url: "data:image/jpeg;base64,\(data.base64EncodedString())"))
        }
    }

    enum CodingKeys: String, CodingKey { case role, content }

    init(role: String, content: String? = nil, parts: [Part]? = nil) {
        self.role = role; self.content = content; self.parts = parts
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        role = try c.decode(String.self, forKey: .role)
        content = try? c.decodeIfPresent(String.self, forKey: .content)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(role, forKey: .role)
        if let parts { try c.encode(parts, forKey: .content) } else { try c.encodeIfPresent(content, forKey: .content) }
    }
}

/// One request to OpenRouter's chat completions endpoint. Plain URLSession + Codable:
/// OpenRouter is a single JSON POST, so no SDK is needed.
enum OpenRouter {
    struct Failure: LocalizedError {
        var message: String
        var errorDescription: String? { message }
    }

    private struct Request: Encodable {
        var model: String
        var messages: [APIMessage]
        var responseFormat: ResponseFormat
        var provider: Provider

        struct ResponseFormat: Encodable {
            var type = "json_schema"
            var jsonSchema: Schema
            struct Schema: Encodable { var name: String; var strict = true; var schema: JSONValue }
            enum CodingKeys: String, CodingKey { case type; case jsonSchema = "json_schema" }
        }
        /// Route only to providers that honour the JSON schema (and, if asked, keep no data).
        struct Provider: Encodable {
            var requireParameters = true
            var dataCollection: String?
            enum CodingKeys: String, CodingKey {
                case requireParameters = "require_parameters"
                case dataCollection = "data_collection"
            }
        }

        enum CodingKeys: String, CodingKey {
            case model, messages, provider
            case responseFormat = "response_format"
        }
    }

    private struct Response: Decodable {
        var choices: [Choice]?
        var error: APIError?
        struct Choice: Decodable {
            var message: APIMessage
            var finishReason: String?
            enum CodingKeys: String, CodingKey { case message; case finishReason = "finish_reason" }
        }
        struct APIError: Decodable {
            var message: String
            var metadata: Metadata?
            struct Metadata: Decodable { var raw: String? }
        }
    }

    /// Sends the conversation and returns the reply, a JSON object matching `schema`.
    static func complete(model: String, key: String, messages: [APIMessage], schemaName: String,
                         schema: JSONValue, noDataCollection: Bool,
                         timeout: TimeInterval = 120) async throws -> String {
        var request = URLRequest(url: URL(string: "https://openrouter.ai/api/v1/chat/completions")!)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Tutor", forHTTPHeaderField: "X-Title")
        request.httpBody = try JSONEncoder().encode(Request(
            model: model, messages: messages,
            responseFormat: .init(jsonSchema: .init(name: schemaName, schema: schema)),
            provider: .init(dataCollection: noDataCollection ? "deny" : nil)))

        let (data, http) = try await URLSession.shared.data(for: request)
        let response = try? JSONDecoder().decode(Response.self, from: data)
        if let error = response?.error {
            // "Provider returned error" alone says nothing; the provider's own message is in raw.
            throw Failure(message: [error.message, error.metadata?.raw].compactMap { $0 }.joined(separator: ": "))
        }
        guard let status = (http as? HTTPURLResponse)?.statusCode, status == 200 else {
            throw Failure(message: "OpenRouter answered with an error (\((http as? HTTPURLResponse)?.statusCode ?? 0)).")
        }
        if response?.choices?.first?.finishReason == "length" {
            throw Failure(message: "The model ran out of room before finishing its reply. Try again or pick another model.")
        }
        guard let content = response?.choices?.first?.message.content, !content.isEmpty else {
            throw Failure(message: "The model sent an empty reply. Try again or pick another model.")
        }
        return content
    }
}
