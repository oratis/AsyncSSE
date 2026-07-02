import Foundation

/// A single Server-Sent Event, as produced by an `text/event-stream` response.
public struct ServerSentEvent: Sendable, Equatable {
    /// The `event:` field. `nil` means the default type (`"message"` per spec).
    public var event: String?
    /// The payload: every `data:` line in the block, joined with `\n`.
    public var data: String
    /// The `id:` field, if the server set one.
    public var id: String?
    /// The `retry:` reconnection time in milliseconds, if the server set one.
    public var retry: Int?

    public init(event: String? = nil, data: String = "", id: String? = nil, retry: Int? = nil) {
        self.event = event
        self.data = data
        self.id = id
        self.retry = retry
    }
}

public extension ServerSentEvent {
    /// `true` when the payload is the OpenAI-style end-of-stream sentinel `[DONE]`.
    var isDone: Bool { data == "[DONE]" }

    /// Decode the `data` payload as JSON into a `Decodable` type.
    ///
    /// Returns `nil` when the payload isn't valid JSON for `T` — including the
    /// `[DONE]` sentinel — so a streaming loop can simply `guard let chunk = event.decode(Chunk.self)`.
    func decode<T: Decodable>(_ type: T.Type, decoder: JSONDecoder = JSONDecoder()) -> T? {
        guard let bytes = data.data(using: .utf8) else { return nil }
        return try? decoder.decode(T.self, from: bytes)
    }
}
