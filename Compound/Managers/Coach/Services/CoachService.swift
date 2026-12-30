//
//  CoachService.swift
//  Compound
//

import Foundation
import FirebaseFunctions

@MainActor
protocol CoachService {
    /// Asks one question and streams the answer. Fails with a `CoachError`. Letting go of the
    /// stream stops the coach, and the server then saves nothing.
    func ask(_ question: CoachQuestion) -> AsyncThrowingStream<CoachStreamEvent, Error>
}

// MARK: - What the function is sent, and sends

struct CoachRequest: Encodable, Equatable, Sendable {
    struct Context: Encodable, Equatable, Sendable {
        let kind: String
        let id: String?
        let date: String?
    }

    let chatId: String
    let message: String
    let context: Context
    /// Which set of blocks this app can draw.
    let blockSet = 1
    /// Left out unless true, like the other apps.
    let regenerate: Bool?

    enum CodingKeys: String, CodingKey {
        case chatId, message, context, regenerate
        case blockSet = "ui"
    }

    init(_ question: CoachQuestion) {
        chatId = question.chatId
        message = question.message
        context = Context(kind: question.context.kind.rawValue, id: question.context.id, date: question.context.date)
        regenerate = question.isAgain ? true : nil
    }
}

/// One step of the stream. An empty one says only that the coach is still at work.
struct CoachChunk: Decodable, Sendable {
    let text: String
    /// What it has started to read.
    let tool: String?
    let block: CoachBlock?

    private enum CodingKeys: String, CodingKey {
        case text, status, block
    }

    private struct Status: Decodable {
        let tool: String?
    }

    init(text: String = "", tool: String? = nil, block: CoachBlock? = nil) {
        self.text = text
        self.tool = tool
        self.block = block
    }

    /// Never throws for a part it can't read: the answer comes whole at the end.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        text = (try? container.decodeIfPresent(String.self, forKey: .text)) ?? ""
        tool = (try? container.decodeIfPresent(Status.self, forKey: .status))?.tool
        block = try? container.decodeIfPresent(CoachBlock.self, forKey: .block)
    }
}

struct CoachResult: Decodable, Sendable {
    let messageId: String
    let text: String
    let remainingToday: Int
    let blocks: [CoachBlock]

    private enum CodingKeys: String, CodingKey {
        case messageId, text, remainingToday, blocks
    }

    init(messageId: String, text: String, remainingToday: Int, blocks: [CoachBlock] = []) {
        self.messageId = messageId
        self.text = text
        self.remainingToday = remainingToday
        self.blocks = blocks
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        messageId = try container.decode(String.self, forKey: .messageId)
        text = try container.decode(String.self, forKey: .text)
        remainingToday = try container.decode(Int.self, forKey: .remainingToday)
        blocks = (try? container.decodeIfPresent(ReadableList<CoachBlock>.self, forKey: .blocks))?.elements ?? []
    }
}

enum CoachReply: Sendable {
    case chunk(CoachChunk)
    case result(CoachResult)
}

/// The `coachChat` callable: its answer as it is written, or whole.
@MainActor
struct CoachFunction {
    let stream: (CoachRequest) -> AsyncThrowingStream<CoachReply, Error>
    let call: (CoachRequest) async throws -> CoachResult

    /// In `europe-west4`, beside the Firestore data it reads.
    static var firebase: CoachFunction {
        let functions = Functions.functions(region: "europe-west4")
        // Tools read history before the model answers; the default 70 seconds is tight for that.
        let timeout: TimeInterval = 120
        return CoachFunction(
            stream: { request in
                AsyncThrowingStream { continuation in
                    let task = Task {
                        do {
                            var callable: Callable<CoachRequest, StreamResponse<CoachChunk, CoachResult>> = functions.httpsCallable("coachChat")
                            callable.timeoutInterval = timeout
                            for try await response in try callable.stream(request) {
                                switch response {
                                case .message(let chunk): continuation.yield(.chunk(chunk))
                                case .result(let result): continuation.yield(.result(result))
                                }
                            }
                            continuation.finish()
                        } catch {
                            continuation.finish(throwing: error)
                        }
                    }
                    continuation.onTermination = { _ in task.cancel() }
                }
            },
            call: { request in
                var callable: Callable<CoachRequest, CoachResult> = functions.httpsCallable("coachChat")
                callable.timeoutInterval = timeout
                return try await callable.call(request)
            }
        )
    }
}

// MARK: - The service

struct ProductionCoachService: CoachService {

    var function = CoachFunction.firebase

    func ask(_ question: CoachQuestion) -> AsyncThrowingStream<CoachStreamEvent, Error> {
        let request = CoachRequest(question)
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    continuation.yield(.finished(try await answer(to: request, continuation)))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: Self.coachError(from: error))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// When the stream breaks with no reason before anything came, this asks once more for the
    /// whole answer: a refusal that comes in place of a stream loses its reason. Once something has
    /// come the answer may be saved already, and asking again would save it twice.
    private func answer(to request: CoachRequest, _ continuation: AsyncThrowingStream<CoachStreamEvent, Error>.Continuation) async throws -> CoachAnswer {
        var streamed: [CoachBlock] = []
        var isAnswering = false
        do {
            for try await reply in function.stream(request) {
                switch reply {
                case .chunk(let chunk):
                    isAnswering = true
                    if let block = chunk.block { streamed.append(block) }
                    chunk.events.forEach { continuation.yield($0) }
                case .result(let result):
                    return result.answer(streamed: streamed)
                }
            }
            throw CoachError.unavailable
        } catch {
            guard !isAnswering, !Task.isCancelled, Self.hasNoReason(error) else { throw error }
        }
        return try await function.call(request).answer(streamed: [])
    }

    private static func reason(of error: NSError) -> String? {
        (error.userInfo[FunctionsErrorDetailsKey] as? [String: Any])?["reason"] as? String
    }

    private static func hasNoReason(_ error: Error) -> Bool {
        let error = error as NSError
        guard error.domain == FunctionsErrorDomain, let code = FunctionsErrorCode(rawValue: error.code) else { return true }
        switch code {
        case .unknown, .invalidArgument, .failedPrecondition, .permissionDenied, .resourceExhausted: return reason(of: error) == nil
        default: return false
        }
    }

    /// The function's refusals carry a `reason` in their details; this reads them as the app's.
    static func coachError(from error: Error) -> CoachError {
        if let error = error as? CoachError { return error }
        let error = error as NSError
        guard error.domain == FunctionsErrorDomain, let code = FunctionsErrorCode(rawValue: error.code) else { return .unavailable }
        switch (code, reason(of: error)) {
        case (.failedPrecondition, "consent"): return .consentRequired
        case (.failedPrecondition, "past_day"): return .pastDay
        case (.permissionDenied, "premium"): return .premiumRequired
        case (.resourceExhausted, "burst"): return .tooManyAtOnce
        case (.resourceExhausted, _): return .dailyLimitReached
        default: return [.unavailable, .deadlineExceeded, .internal, .unknown, .cancelled].contains(code) ? .unavailable : .failed
        }
    }
}

private extension CoachChunk {
    var events: [CoachStreamEvent] {
        var events: [CoachStreamEvent] = []
        if !text.isEmpty { events.append(.text(text)) }
        if let tool { events.append(.reading(tool: tool)) }
        if let block { events.append(.block(block)) }
        return events
    }
}

private extension CoachResult {
    /// The stream can lose a block at its end; the result has them all.
    func answer(streamed: [CoachBlock]) -> CoachAnswer {
        CoachAnswer(messageId: messageId, text: text, remainingToday: remainingToday, blocks: blocks.count > streamed.count ? blocks : streamed)
    }
}

// MARK: - Mock

/// Answers word by word, as the real coach streams, for previews and the Mock scheme.
struct MockCoachService: CoachService {

    var error: CoachError?
    var wordDelay: Duration = .milliseconds(30)

    func ask(_ question: CoachQuestion) -> AsyncThrowingStream<CoachStreamEvent, Error> {
        let text = "Over the last four weeks you trained **3.5 times a week** and your bench press estimated 1RM rose from 95 kg to 101 kg.\n\n- 14 sessions since 7 September\n- Every planned set logged"
        let error = error
        let wordDelay = wordDelay
        return AsyncThrowingStream { continuation in
            let task = Task {
                if let error {
                    continuation.finish(throwing: error)
                    return
                }
                continuation.yield(.reading(tool: "get_workout_history"))
                try? await Task.sleep(for: wordDelay * 20)
                for word in text.split(separator: " ", omittingEmptySubsequences: false) {
                    try? await Task.sleep(for: wordDelay)
                    continuation.yield(.text("\(word) "))
                }
                let messageId = UUID().uuidString
                let blocks = CoachBlock.mocks(answerId: messageId, day: .now)
                for block in blocks {
                    continuation.yield(.reading(tool: "show_block"))
                    try? await Task.sleep(for: wordDelay * 5)
                    continuation.yield(.block(block))
                }
                continuation.yield(.finished(CoachAnswer(messageId: messageId, text: text, remainingToday: 49, blocks: blocks)))
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
