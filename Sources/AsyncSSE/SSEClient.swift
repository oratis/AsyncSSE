import Foundation

/// A tiny, dependency-free Server-Sent Events client built on Swift Concurrency.
///
/// Each method returns an `AsyncThrowingStream<ServerSentEvent, Error>` you can
/// drive with `for try await` — cancel the surrounding `Task` (or break out of
/// the loop) and the underlying `URLSession` request is torn down automatically.
///
/// ```swift
/// let client = SSEClient()
/// let body = try JSONSerialization.data(withJSONObject: ["message": "hi"])
/// for try await event in client.events(posting: body, to: url, headers: ["Authorization": "Bearer …"]) {
///     if event.isDone { break }
///     guard let chunk = event.decode(Chunk.self) else { continue }
///     print(chunk.delta)
/// }
/// ```
public struct SSEClient: Sendable {
    public let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    /// Stream events for a fully-prepared request. Adds `Accept: text/event-stream`
    /// unless the caller already set an `Accept` header.
    public func events(for request: URLRequest) -> AsyncThrowingStream<ServerSentEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var req = request
                    if req.value(forHTTPHeaderField: "Accept") == nil {
                        req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                    }

                    let (bytes, response) = try await session.bytes(for: req)
                    if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                        throw SSEError.httpStatus(http.statusCode)
                    }

                    var parser = SSEParser()
                    for try await line in bytes.lines {
                        try Task.checkCancellation()
                        if let event = parser.consume(line: line) {
                            continuation.yield(event)
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// GET an SSE endpoint.
    public func events(from url: URL, headers: [String: String] = [:]) -> AsyncThrowingStream<ServerSentEvent, Error> {
        var req = URLRequest(url: url)
        for (key, value) in headers { req.setValue(value, forHTTPHeaderField: key) }
        return events(for: req)
    }

    /// POST a body to an SSE endpoint — the shape LLM chat/completions APIs use.
    /// Defaults `Content-Type` to `application/json`; override it via `headers`.
    public func events(
        posting body: Data,
        to url: URL,
        method: String = "POST",
        headers: [String: String] = [:]
    ) -> AsyncThrowingStream<ServerSentEvent, Error> {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.httpBody = body
        if headers["Content-Type"] == nil {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        for (key, value) in headers { req.setValue(value, forHTTPHeaderField: key) }
        return events(for: req)
    }
}
