//
//  CoachConversationTests.swift
//  CompoundUnitTests
//
//  The coach's conversation, its Markdown and its drawings: the same cases as the React Native
//  app's `conversation.test.ts`, `markdown.test.ts` and `blocks.test.ts`.
//

import Foundation
import Testing
@testable import Compound

struct CoachConversationTests {

    private let now = Date(dayKey: "2026-12-27") ?? .distantPast
    private let today = "2026-12-27"
    private let finished = CoachStreamEvent.finished(CoachAnswer(messageId: "a2", text: "Answer", remainingToday: 40))

    private func said(_ id: String, _ role: CoachMessage.Role, _ text: String? = nil) -> CoachMessage {
        CoachMessage(id: id, role: role, text: text ?? id, createdAt: now)
    }

    private var before: [CoachMessage] { [said("q1", .user), said("a1", .assistant)] }

    private func asking(chatId: String? = nil) -> CoachConversation {
        var state = CoachConversation(chatId: chatId ?? today)
        state.ask(said("q2", .user, "How?"), run: 1, saved: before)
        return state
    }

    private func ids(_ state: CoachConversation, saved: [CoachMessage]? = nil) -> [String] {
        state.messages(saved: saved ?? before).map(\.id)
    }

    @Test func theQuestionShowsAtOnceThenTheAnswerAsItIsWritten() {
        var state = asking()
        state.receive(.reading(tool: "get_steps"), run: 1, now: now)
        #expect(ids(state) == ["q1", "a1", "q2"])
        #expect(state.answering?.tool == "get_steps")
        state.receive(.text("You "), run: 1, now: now)
        state.receive(.text("walked."), run: 1, now: now)
        #expect(state.answering?.text == "You walked.")
        #expect(state.answering?.tool == nil)
    }

    @Test func anExchangeShowsOnceWheneverTheSavedChatHasIt() {
        let saved = before + [said("server-q", .user, "How?"), said("a2", .assistant)]
        var state = asking()
        // Saved just before it is answered.
        #expect(ids(state, saved: saved) == ["q1", "a1", "q2"])
        state.receive(finished, run: 1, now: now)
        #expect(ids(state) == ["q1", "a1", "q2", "a2"])
        #expect(ids(state, saved: saved) == ["q1", "a1", "server-q", "a2"])
    }

    @Test func aStoppedQuestionStaysAndIsAskedAgainAsTheNewest() {
        var state = asking()
        #expect(state.fail(.unavailable, run: 1) == .kept)
        #expect(state.unanswered == ["q2": .failed(.unavailable)])

        state = asking()
        state.stop()
        #expect(state.unanswered == ["q2": .stopped])
        // What still arrives goes nowhere.
        let stopped = state
        state.receive(finished, run: 1, now: now)
        #expect(state.fail(.failed, run: 1) == .ignored)
        #expect(state == stopped)

        state.ask(said("q3", .user, "How?"), run: 2, saved: before, retries: "q2")
        #expect(ids(state) == ["q1", "a1", "q3"])
        #expect(state.unanswered.isEmpty)
    }

    @Test func aRefusedQuestionGoesBackInTheField() {
        var state = asking()
        #expect(state.fail(.consentRequired, run: 1) == .returned("How?"))
        #expect(state.gate == .consent)
        #expect(ids(state) == ["q1", "a1"])
        state.passGate()
        #expect(state.gate == nil)
    }

    /// The question stays in the old day's chat until the person goes on in today's.
    @Test func aQuestionInADayOldChatWaitsThere() {
        var state = asking(chatId: "2026-12-26")
        #expect(state.fail(.pastDay, run: 1) == .kept)
        #expect(state.unanswered == ["q2": .failed(.pastDay)])
        state.takeBack("q2")
        #expect(ids(state) == ["q1", "a1"])
        #expect(state.unanswered.isEmpty)
    }

    @Test func aQuestionIsHeldWithoutBeingAsked() {
        var state = CoachConversation(chatId: today)
        state.hold(said("q2", .user), why: .noSignal)
        #expect(ids(state) == ["q1", "a1", "q2"])
        #expect(state.answering == nil)
        #expect(!state.hasAsked)
        // Held again, it is still there once.
        state.hold(said("q3", .user), why: .noSignal, retries: "q2")
        #expect(ids(state) == ["q1", "a1", "q3"])
        #expect(state.unanswered == ["q3": .noSignal])
        // Only a question with no answer can be taken back.
        state.takeBack("a1")
        #expect(ids(state) == ["q1", "a1", "q3"])
    }

    @Test func whatTheAppKnowsSaysMoreThanTheError() {
        var state = asking()
        #expect(state.fail(.unavailable, run: 1, why: .noSignal) == .kept)
        #expect(state.unanswered == ["q2": .noSignal])
    }

    @Test func anotherAnswerTakesTheOldOnesPlace() {
        var state = CoachConversation(chatId: today)
        state.askAgain(before[0], inPlaceOf: "a1", run: 1, saved: before)
        #expect(ids(state) == ["q1"])
        state.receive(finished, run: 1, now: now)
        #expect(ids(state) == ["q1", "a2"])
        #expect(ids(state, saved: [said("server-q", .user), said("a2", .assistant)]) == ["server-q", "a2"])
    }

    @Test func theOldAnswerComesBackWhenAnotherFails() {
        var asked = CoachConversation(chatId: today)
        asked.askAgain(before[0], inPlaceOf: "a1", run: 1, saved: before)

        var failed = asked
        #expect(failed.fail(.unavailable, run: 1) == .oldAnswerKept)
        #expect(ids(failed) == ["q1", "a1"])
        #expect(failed.unanswered.isEmpty)

        var stopped = asked
        stopped.stop()
        #expect(ids(stopped) == ["q1", "a1"])
        #expect(stopped.unanswered.isEmpty)

        var refused = asked
        #expect(refused.fail(.premiumRequired, run: 1) == .gated)
        #expect(refused.gate == .premium)
    }

    @Test func onlyTheNewestAnswerCanBeAskedForAgain() {
        #expect(CoachConversation.lastExchange(in: before)?.answer.id == "a1")
        #expect(CoachConversation.lastExchange(in: before + [said("q2", .user)]) == nil)
        #expect(CoachConversation.lastExchange(in: [said("a1", .assistant)]) == nil)
    }

    @Test func chatsAreListedByDayWithTheDaysOwnFirst() throws {
        func chat(_ id: String, _ dayKey: String, hour: Int, day: String? = nil) throws -> CoachChat {
            let date = try #require(Date(dayKey: dayKey)).addingTimeInterval(TimeInterval(hour) * 3600)
            return CoachChat(id: id, title: id, createdAt: date, updatedAt: date, contextKind: nil, messages: [], day: day)
        }
        let days = CoachChatDay.days(of: [
            try chat("older", "2026-12-20", hour: 9), try chat("early", "2026-12-26", hour: 8),
            try chat("late", "2026-12-26", hour: 20), try chat("own", "2026-12-26", hour: 7, day: "2026-12-26")
        ])
        #expect(days.map(\.day) == ["2026-12-26", "2026-12-20"])
        #expect(days.map { $0.chats.map(\.id) } == [["own", "late", "early"], ["older"]])
    }
}

struct CoachMarkdownTests {

    /// The bold stretches.
    private func strong(_ text: AttributedString) -> [String] {
        text.runs.filter { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true }.map { String(text[$0.range].characters) }
    }

    @Test func boldItalicsCodeAndLinksAreRead() {
        let text = CoachMarkdown.text("Up **1.2 kg** in _four_ weeks, *about* `0.3` a [week](https://x.y).")
        #expect(String(text.characters) == "Up 1.2 kg in four weeks, about 0.3 a week.")
        #expect(strong(text) == ["1.2 kg"])
        #expect(!text.runs.contains { $0.link != nil })
    }

    @Test func headingsAndBulletsAreRead() {
        let text = CoachMarkdown.text("## This week\n- Bench\n  * Rows\n1. Rest")
        #expect(String(text.characters) == "This week\n•\u{00A0}Bench\n  •\u{00A0}Rows\n1. Rest")
        #expect(strong(text) == ["This week"])
    }

    @Test func whatDoesNotPairUpIsLeft() {
        let text = "3 * 8 at 60 * 0.9, get_steps and **open"
        #expect(CoachMarkdown.plainText(text) == text)
    }

    @Test func aBoldStretchStillBeingWrittenIsClosed() {
        let text = CoachMarkdown.text("Up **1.2", isStreaming: true)
        #expect(String(text.characters) == "Up 1.2")
        #expect(strong(text) == ["1.2"])
        #expect(!String(CoachMarkdown.text("Up **", isStreaming: true).characters).contains("*"))
    }
}

struct CoachDrawingTests {

    private func drawing(_ component: String, _ props: [String: CoachJSON], data: CoachJSON = .object([:])) -> CoachDrawing? {
        CoachDrawing(block: .mock(component: component, props: props, data: data))
    }

    @Test func everyKindIsRead() {
        #expect(CoachBlock.mocks(answerId: "a", day: .now).allSatisfy { CoachDrawing(block: $0) != nil })
    }

    @Test func valuesAreReadInPlaceAndFromTheData() {
        #expect(drawing("FollowUps", ["questions": .array([.string("Why?")])]) == .followUps(["Why?"]))
        let row = CoachJSON.object(["nutrient": .string("fat"), "value": .null, "target": .integer(70), "unit": .string("g")])
        #expect(
            drawing("TargetBars", ["day": .string("today"), "rows": .object(["path": .string("/a~1b/0")])], data: .object(["a/b": .array([.array([row])])]))
                == .targets(.init(day: nil, rows: [.init(nutrient: .fat, value: nil, target: 70, unit: .grams)]))
        )
    }

    @Test func anEmptyTrendIsNone() {
        let steps = drawing("TrendChart", ["metric": .string("steps"), "points": .array([]), "trend": .array([]), "unit": .string("steps")])
        #expect(steps == .trend(.init(metric: .steps, points: [], trend: nil, unit: .steps, exerciseName: nil)))
    }

    @Test func anEstimatedOneRepMaxNamesItsExercise() {
        func stat(_ key: String) -> CoachDrawing? {
            drawing("StatRow", ["stats": .array([
                .object(["key": .string(key), "value": .integer(101), "unit": .string("kg"), "exerciseName": .string("Bench")])
            ])])
        }
        #expect(stat("exercise_e1rm:bench:flat") == .stats([.init(key: .exerciseOneRepMax, value: 101, unit: .kilograms, exerciseName: "Bench")]))
        #expect(stat("exercise_e1rm") == nil)
    }

    @Test func whatCannotBeDrawnIsLeftToItsWords() {
        #expect(drawing("Hologram", [:]) == nil)
        #expect(drawing("Actions", ["actions": .array([.object(["kind": .string("open_exercise")])])]) == nil)
        #expect(drawing("Actions", ["actions": .array([.object(["kind": .string("delete_everything")])])]) == nil)
        #expect(drawing("FollowUps", ["questions": .object(["path": .string("/questions")])]) == nil)
        #expect(CoachDrawing(block: CoachBlock(surfaceId: "s", kind: "test", asOf: "2026-12-27", fallback: "In words", messages: [])) == nil)
    }

    @Test func aBlockThatCannotBeReadIsLeftOutOfItsAnswer() throws {
        let json = #"{"id":"a","role":"assistant","text":"Well.","created_at":0,"blocks":[{"kind":"odd"},{"surfaceId":"s","kind":"k","as_of":"2026-12-27","fallback":"f","messages":[]}]}"#
        let message = try JSONDecoder().decode(CoachMessage.self, from: Data(json.utf8))
        #expect(message.blocks?.map(\.surfaceId) == ["s"])
    }

    @Test func figuresCarryTheirUnits() {
        let english = Locale(identifier: "en_US")
        #expect(CoachWords.figure(72.34, unit: .kilograms, locale: english) == "72.3 kg")
        #expect(CoachWords.figure(-0.35, unit: .kilogramsPerWeek, locale: english) == "-0.35 kg a week")
        #expect(CoachWords.figure(8402, unit: .steps, locale: english) == "8,402 steps")
        #expect(CoachWords.figure(nil, unit: .kcal, locale: english) == Format.placeholder)
        let row = CoachDrawing.TargetRow(nutrient: .calories, value: 1640, target: 2200, unit: .kcal)
        #expect(CoachWords.progress(of: row, locale: english) == "1,640 / 2,200 kcal")
    }
}
