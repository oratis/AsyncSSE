import Foundation

/// Incremental parser for the Server-Sent Events wire format
/// ([WHATWG HTML §9.2](https://html.spec.whatwg.org/multipage/server-sent-events.html)).
///
/// Feed it one decoded line at a time with ``consume(line:)`` — it returns a
/// completed ``ServerSentEvent`` each time a blank line dispatches the buffered
/// block, and `nil` otherwise. It is a value type and holds no I/O, which makes
/// it trivial to unit-test against raw fixtures.
///
/// ```swift
/// var parser = SSEParser()
/// for try await line in bytes.lines {
///     if let event = parser.consume(line: line) { handle(event) }
/// }
/// ```
public struct SSEParser: Sendable {
    private var event: String?
    private var data = ""
    private var id: String?
    private var retry: Int?
    private var sawData = false

    public init() {}

    /// Feed one line (without its trailing newline). Returns a ``ServerSentEvent``
    /// when this blank line dispatches a buffered event, otherwise `nil`.
    public mutating func consume(line: String) -> ServerSentEvent? {
        // Blank line → dispatch the buffered block.
        if line.isEmpty {
            // Reset the per-event buffers afterward. `id` intentionally persists
            // (it's the stream's "last event ID" per spec); `retry`/`event`/`data` don't.
            defer { event = nil; data = ""; retry = nil; sawData = false }
            guard sawData else { return nil }   // no `data:` field ⇒ nothing to dispatch
            var payload = data
            if payload.hasSuffix("\n") { payload.removeLast() }  // strip the trailing LF we appended
            return ServerSentEvent(event: event, data: payload, id: id, retry: retry)
        }

        // Comment line (starts with a colon) → ignore.
        if line.hasPrefix(":") { return nil }

        // Split into `field: value`, removing one optional leading space from the value.
        let field: Substring
        let value: Substring
        if let colon = line.firstIndex(of: ":") {
            field = line[line.startIndex..<colon]
            var v = line[line.index(after: colon)...]
            if v.hasPrefix(" ") { v = v.dropFirst() }
            value = v
        } else {
            field = Substring(line)   // a bare field name with no colon → empty value
            value = ""
        }

        switch field {
        case "event":
            event = String(value)
        case "data":
            data += value
            data += "\n"
            sawData = true
        case "id":
            if !value.contains("\0") { id = String(value) }   // ignore IDs containing NUL, per spec
        case "retry":
            if let n = Int(value), n >= 0 { retry = n }
        default:
            break   // unknown field → ignore
        }
        return nil
    }
}
