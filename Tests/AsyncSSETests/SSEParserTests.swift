import XCTest
@testable import AsyncSSE

final class SSEParserTests: XCTestCase {
    /// Feed a raw SSE text block line-by-line and collect the dispatched events.
    private func parse(_ text: String) -> [ServerSentEvent] {
        var parser = SSEParser()
        var out: [ServerSentEvent] = []
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            if let event = parser.consume(line: String(line)) { out.append(event) }
        }
        return out
    }

    func testSingleDataLine() {
        let events = parse("data: hello\n\n")
        XCTAssertEqual(events, [ServerSentEvent(data: "hello")])
    }

    func testMultiLineDataJoinedWithNewline() {
        let events = parse("data: a\ndata: b\ndata: c\n\n")
        XCTAssertEqual(events.first?.data, "a\nb\nc")
    }

    func testEventTypeAndData() {
        let events = parse("event: ping\ndata: {}\n\n")
        XCTAssertEqual(events.first?.event, "ping")
        XCTAssertEqual(events.first?.data, "{}")
    }

    func testIdAndRetry() {
        let events = parse("id: 42\nretry: 3000\ndata: x\n\n")
        XCTAssertEqual(events.first?.id, "42")
        XCTAssertEqual(events.first?.retry, 3000)
        XCTAssertEqual(events.first?.data, "x")
    }

    func testCommentLinesIgnored() {
        let events = parse(": keep-alive\ndata: hi\n\n")
        XCTAssertEqual(events, [ServerSentEvent(data: "hi")])
    }

    func testOnlyOneLeadingSpaceStripped() {
        let events = parse("data:  two-leading-spaces\n\n")
        XCTAssertEqual(events.first?.data, " two-leading-spaces")
    }

    func testFieldWithNoValue() {
        // "data" with no colon is a valid field with an empty value.
        let events = parse("data\n\n")
        XCTAssertEqual(events.first?.data, "")
    }

    func testEmptyDataStillDispatches() {
        let events = parse("data:\n\n")
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.data, "")
    }

    func testBlockWithoutDataDoesNotDispatch() {
        // An `event:`/`id:` block with no `data:` field dispatches nothing.
        let events = parse("event: ping\nid: 7\n\n")
        XCTAssertTrue(events.isEmpty)
    }

    func testMultipleEventsInOneStream() {
        let events = parse("data: first\n\ndata: second\n\ndata: third\n\n")
        XCTAssertEqual(events.map(\.data), ["first", "second", "third"])
    }

    func testEventTypeResetsBetweenEvents() {
        let events = parse("event: a\ndata: 1\n\ndata: 2\n\n")
        XCTAssertEqual(events[0].event, "a")
        XCTAssertNil(events[1].event, "event type must not leak into the next block")
    }

    func testLastEventIdPersistsAcrossEvents() {
        // Per spec, `id` is sticky until the server sends a new one.
        let events = parse("id: 99\ndata: a\n\ndata: b\n\n")
        XCTAssertEqual(events[0].id, "99")
        XCTAssertEqual(events[1].id, "99")
    }

    func testDoneSentinel() {
        let events = parse("data: [DONE]\n\n")
        XCTAssertTrue(events.first?.isDone == true)
    }

    struct Chunk: Decodable, Equatable { let n: Int }

    func testJSONDecode() {
        let events = parse("data: {\"n\": 7}\n\n")
        XCTAssertEqual(events.first?.decode(Chunk.self), Chunk(n: 7))
    }

    func testDecodeReturnsNilForNonJSON() {
        let events = parse("data: [DONE]\n\n")
        XCTAssertNil(events.first?.decode(Chunk.self))
    }

    func testUnknownFieldsIgnored() {
        let events = parse("foo: bar\ndata: ok\n\n")
        XCTAssertEqual(events.first?.data, "ok")
    }
}
