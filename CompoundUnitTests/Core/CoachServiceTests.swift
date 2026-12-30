//
//  CoachServiceTests.swift
//  CompoundUnitTests
//
//  What the coach is sent and how its stream is read: the same cases as the React Native app's
//  `coach.test.ts`.
//

import FirebaseFunctions
import Foundation
import Testing
@testable import Compound

@MainActor
struct CoachServiceTests {

    /// Counts the calls and keeps the requests.
    @MainActor
    private final class Server {
        var chunks: [CoachChunk] = []
        var error: Error?
        private(set) var requests: [CoachRequest] = []
        private(set) var calls = 0
        let result = CoachResult(messageId: "a", text: "Well.", remainingToday: 12)

        var function: CoachFunction {
            CoachFunction(
                stream: { request in
                    self.requests.append(request)
                    let (chunks, error, result) = (self.chunks, self.error, self.result)
                    return AsyncThrowingStream { continuation in
                        for chunk in chunks { continuation.yield(.chunk(chunk)) }
                        if error == nil { continuation.yield(.result(result)) }
                        continuation.finish(throwing: error)
                    }
                },
                call: { _ in
                    self.calls += 1
                    return self.result
                }
            )
        }
    }

    private let question = CoachQuestion(chatId: "2026-12-27", message: "How?", context: CoachContext(kind: .exercise, id: "bench", title: "Bench"))
    private let answered = CoachStreamEvent.finished(CoachAnswer(messageId: "a", text: "Well.", remainingToday: 12))

    private func refusal(_ code: FunctionsErrorCode, reason: String? = nil) -> NSError {
        NSError(domain: FunctionsErrorDomain, code: code.rawValue, userInfo: reason.map { [FunctionsErrorDetailsKey: ["reason": $0]] } ?? [:])
    }

    /// What the app hears, and how it ends.
    private func hear(_ server: Server) async -> ([CoachStreamEvent], CoachError?) {
        var events: [CoachStreamEvent] = []
        do {
            for try await event in ProductionCoachService(function: server.function).ask(question) { events.append(event) }
            return (events, nil)
        } catch {
            return (events, error as? CoachError)
        }
    }

    private func json(_ request: CoachRequest) throws -> NSDictionary {
        try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as? NSDictionary)
    }

    @Test func itSendsWhatTheQuestionIsAboutButNotItsTitle() throws {
        #expect(try json(CoachRequest(question)) == [
            "chatId": "2026-12-27", "message": "How?", "context": ["kind": "exercise", "id": "bench"], "ui": 1
        ])
        var again = question
        again.isAgain = true
        #expect(try json(CoachRequest(again))["regenerate"] as? Bool == true)
    }

    @Test func itStreamsTheAnswerAndKeepsItsDrawings() async {
        let block = CoachBlock.mock(component: "FollowUps", props: [:])
        let server = Server()
        server.chunks = [CoachChunk(tool: "get_steps"), CoachChunk(), CoachChunk(text: "Well."), CoachChunk(block: block)]
        let (events, error) = await hear(server)
        #expect(error == nil)
        #expect(events == [
            .reading(tool: "get_steps"), .text("Well."), .block(block),
            .finished(CoachAnswer(messageId: "a", text: "Well.", remainingToday: 12, blocks: [block]))
        ])
    }

    @Test func aChunkIsReadAsFarAsItCanBe() throws {
        let odd = try JSONDecoder().decode(CoachChunk.self, from: Data(#"{"text":"","status":{"tool":"get_steps"},"block":{"kind":"odd"}}"#.utf8))
        #expect(odd.tool == "get_steps")
        #expect(odd.block == nil)
        let streamed = try JSONDecoder().decode(
            CoachChunk.self, from: Data(#"{"block":{"surfaceId":"s","kind":"k","asOf":"2026-12-27","fallback":"f","messages":[]}}"#.utf8)
        )
        #expect(streamed.block?.asOf == "2026-12-27")
    }

    @Test func itAsksOnceMoreWhenTheStreamBreaksWithNoReasonBeforeAnythingCame() async {
        let server = Server()
        server.error = refusal(.unknown)
        let (events, error) = await hear(server)
        #expect(events == [answered])
        #expect(error == nil)
        #expect(server.calls == 1)
    }

    /// The answer may be saved already, and asking again would save it twice.
    @Test func itNeverAsksTwiceOnceAnAnswerHasBegun() async {
        let server = Server()
        server.chunks = [CoachChunk(text: "We")]
        server.error = refusal(.unknown)
        let (_, error) = await hear(server)
        #expect(error == .unavailable)
        #expect(server.calls == 0)
    }

    @Test func aRefusalWithItsReasonIsFinal() async {
        let server = Server()
        server.error = refusal(.permissionDenied, reason: "premium")
        let (events, error) = await hear(server)
        #expect(events.isEmpty)
        #expect(error == .premiumRequired)
        #expect(server.calls == 0)
    }
}
