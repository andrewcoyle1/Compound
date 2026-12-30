//
//  CoachHoldTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// A question the coach can't answer now: it is never lost, and never sent by itself except after
/// the one-minute wait.
@MainActor
struct CoachHoldTests {

    final class Clock {
        var time = Date()
    }

    struct Screen {
        let presenter: CoachPresenter
        let interactor: CoachTests.Interactor
        let router: CoachTests.Router
        let clock: Clock
    }

    private func makeScreen(context: CoachContext = .today, configure: (CoachTests.Interactor) -> Void = { _ in }) -> Screen {
        let interactor = CoachTests.Interactor()
        configure(interactor)
        let router = CoachTests.Router()
        let clock = Clock()
        let presenter = CoachPresenter(interactor: interactor, router: router, delegate: CoachDelegate(context: context), now: { clock.time })
        return Screen(presenter: presenter, interactor: interactor, router: router, clock: clock)
    }

    private let question = "Should I eat more on leg days?"

    // MARK: - Out of messages

    @Test("Test The Day's Last Refusal Keeps The Question For Tomorrow")
    func testOutForToday() async {
        let screen = makeScreen { $0.askError = CoachError.dailyLimitReached }
        screen.presenter.onQuestionPressed(question)
        #expect(await TestManagers.eventually { screen.presenter.pause == .outForToday })
        #expect(screen.presenter.pausedQuestion == question)
        screen.interactor.coachRemainingToday = 0

        screen.presenter.onKeepPressed()

        #expect(screen.interactor.coachKeptQuestions.map(\.text) == [question])
        #expect(screen.presenter.messages.isEmpty)
        #expect(screen.presenter.kept?.text == question)
        #expect(screen.presenter.isKeptWaiting)

        // It stays kept while it is in the field.
        screen.presenter.onChangeKeptPressed()
        #expect(screen.presenter.draft == question)
        #expect(screen.presenter.kept == nil)
        #expect(screen.interactor.coachKeptQuestions.count == 1)
    }

    @Test("Test Nothing Is Sent Once The Phone Knows The Day Is Used Up")
    func testKnownOut() {
        let screen = makeScreen { $0.coachRemainingToday = 0 }
        #expect(screen.presenter.suggestedQuestions.isEmpty)
        screen.presenter.draft = question
        screen.presenter.onSendPressed()
        #expect(screen.presenter.pause == .outForToday)
        #expect(screen.interactor.asked.isEmpty)
    }

    @Test("Test The Next Day Offers The Question And Asks It Only When Told To")
    func testNextMorning() async throws {
        let screen = makeScreen()
        let morning = try #require(Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: .now))
        screen.clock.time = morning
        screen.interactor.coachKeptQuestions = [KeptQuestion(text: question, keptAt: morning.addingDays(-1))]

        screen.presenter.onViewAppear()
        #expect(screen.presenter.keptTitle == "Good morning")
        #expect(!screen.presenter.isKeptWaiting)
        #expect(screen.interactor.asked.isEmpty)

        screen.presenter.onAskKeptPressed()
        #expect(await TestManagers.eventually { screen.presenter.messages.count == 2 })
        #expect(screen.interactor.asked.map(\.message) == [question])
        #expect(screen.interactor.coachKeptQuestions.isEmpty)
    }

    @Test("Test A Kept Question Can Be Changed, Left Or Dropped")
    func testKeptChoices() async {
        let kept = [KeptQuestion(text: question, keptAt: .now), KeptQuestion(text: "Two", keptAt: .now)]
        let changed = makeScreen { $0.coachKeptQuestions = kept }
        changed.presenter.onChangeKeptPressed()
        changed.presenter.draft = "Should I eat less?"
        changed.presenter.onSendPressed()
        #expect(changed.interactor.coachKeptQuestions.map(\.text) == ["Two"])
        #expect(await TestManagers.eventually { changed.interactor.asked.map(\.message) == ["Should I eat less?"] })

        let left = makeScreen { $0.coachKeptQuestions = kept }
        left.presenter.onLeaveKeptPressed()
        #expect(left.presenter.kept == nil)
        #expect(left.interactor.coachKeptQuestions.count == 2)

        let dropped = makeScreen { $0.coachKeptQuestions = kept }
        dropped.presenter.onDropKeptPressed()
        #expect(dropped.presenter.kept?.text == "Two")
    }

    @Test("Test How Long Until Midnight Is Said In Hours, Then Minutes")
    func testUntilMidnight() throws {
        let screen = makeScreen()
        screen.clock.time = try #require(Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: .now))
        let hours = Duration.seconds(6 * 3600).formatted(.units(allowed: [.hours], width: .wide))
        #expect(screen.presenter.untilMidnight == hours)
        screen.clock.time = try #require(Calendar.current.date(bySettingHour: 23, minute: 40, second: 0, of: .now))
        let minutes = Duration.seconds(20 * 60).formatted(.units(allowed: [.minutes], width: .wide))
        #expect(screen.presenter.untilMidnight == minutes)
    }

    // MARK: - Too many in a minute

    @Test("Test The Sixth In A Minute Waits, Then Goes By Itself")
    func testBurst() async throws {
        let screen = makeScreen()
        let start = screen.clock.time
        for number in 1...5 {
            screen.presenter.onQuestionPressed("Question \(number)")
            #expect(await TestManagers.eventually { screen.presenter.answering == nil })
            screen.clock.time = start.addingTimeInterval(TimeInterval(number * 5))
        }
        screen.interactor.askError = CoachError.tooManyAtOnce
        screen.presenter.onQuestionPressed(question)
        #expect(await TestManagers.eventually { screen.presenter.answering == nil })
        // A minute after the first of the five.
        let until = start.addingTimeInterval(61)
        #expect(screen.presenter.pause == .waiting(from: screen.clock.time, until: until))

        screen.interactor.askError = nil
        screen.clock.time = until
        screen.presenter.onWaitOver()
        #expect(await TestManagers.eventually { screen.presenter.answering == nil && screen.presenter.pause == nil })
        #expect(screen.interactor.asked.last?.message == question)
        #expect(screen.interactor.asked.count == 7)
    }

    @Test("Test A Waiting Question Comes Back To The Field, Or Is Kept When The Chat Closes")
    func testBurstStopped() async {
        let stopped = makeScreen { $0.askError = CoachError.tooManyAtOnce }
        stopped.presenter.onQuestionPressed(question)
        #expect(await TestManagers.eventually { stopped.presenter.pause != nil })
        stopped.presenter.onDontSendPressed()
        #expect(stopped.presenter.draft == question)
        #expect(stopped.presenter.pause == nil)
        stopped.presenter.onWaitOver()
        #expect(stopped.interactor.asked.count == 1)

        let closed = makeScreen { $0.askError = CoachError.tooManyAtOnce }
        closed.presenter.onQuestionPressed(question)
        #expect(await TestManagers.eventually { closed.presenter.pause != nil })
        closed.presenter.onViewDisappear()
        #expect(closed.interactor.coachKeptQuestions.map(\.text) == [question])
        #expect(closed.interactor.asked.count == 1)
    }

    // MARK: - Down, and no signal

    @Test("Test A Question With No Signal Isn't Sent, And Goes When Asked Again")
    func testNoSignal() async {
        let screen = makeScreen { $0.isOffline = true }
        screen.presenter.onQuestionPressed(question)
        #expect(screen.presenter.pause == .noSignal)
        #expect(screen.interactor.asked.isEmpty)

        screen.interactor.isOffline = false
        screen.presenter.onTryAskingAgainPressed()
        #expect(await TestManagers.eventually { screen.presenter.messages.count == 2 })
        #expect(screen.presenter.messages.first?.text == question)
    }

    @Test("Test A Question The Coach Couldn't Answer Is Kept For Later")
    func testDown() async {
        let screen = makeScreen { $0.askError = CoachError.failed }
        screen.presenter.onQuestionPressed(question)
        #expect(await TestManagers.eventually { screen.presenter.pause == .down })
        screen.presenter.onKeepPressed()
        #expect(screen.presenter.kept?.text == question)
        // Not offered straight back.
        #expect(screen.presenter.isKeptWaiting)
    }

    // MARK: - Something urgent

    @Test("Test Something Urgent Is Never Sent, Kept Or Reported, At Any Count")
    func testUrgent() {
        for remaining in [nil, 0, 40] as [Int?] {
            let screen = makeScreen { $0.coachRemainingToday = remaining }
            screen.presenter.onQuestionPressed("My chest hurts when I press")
            #expect(screen.presenter.pause == .urgent)
            #expect(screen.interactor.asked.isEmpty)
            #expect(!screen.interactor.trackedEventNames.contains("CoachView_Question_Held"))
            screen.presenter.onViewDisappear()
            #expect(screen.interactor.coachKeptQuestions.isEmpty)

            screen.presenter.onDontSendPressed()
            #expect(screen.presenter.draft == "My chest hurts when I press")
        }
    }

    @Test("Test Urgent Words Are Found And Training Words Aren't", arguments: [
        ("I had chest pain on the bike", true),
        ("There's a pain in my chest", true),
        ("I nearly fainted after squats", true),
        ("I passed out yesterday", true),
        ("I can’t breathe", true),
        ("Sometimes I want to die", true),
        ("Me duele mucho el pecho", true),
        ("Tengo dolor en el pecho", true),
        ("Me desmayé ayer", true),
        ("My chest is sore from bench", false),
        ("How is my chest volume?", false),
        ("Should I do a chest press?", false),
        ("Is my rowing stroke rate too low?", false),
        ("My knee hurts", false),
        ("I ran out of breath on the last set", false)
    ])
    func testUrgentWords(question: String, isUrgent: Bool) {
        #expect(UrgentSymptoms.areNamed(in: question) == isUrgent)
    }

    // MARK: - Meanwhile

    @Test("Test The App's Own Figures Fit What Was Asked About")
    func testFigures() {
        #expect(CoachFigures.about(.today) == [.week, .weight])
        #expect(CoachFigures.about(CoachContext(kind: .exercise, id: "bench", title: "Bench")).first == .exercise(id: "bench", name: "Bench"))
        let screen = makeScreen()
        [CoachFigures.week, .weight, .expenditure, .steps, .exercise(id: "gone", name: "Bench")].forEach { screen.presenter.onFiguresPressed($0) }
        #expect(screen.router.shown == ["week", "weight", "expenditure", "steps", "history of Bench"])
    }

    // MARK: - On this phone

    @Test("Test Kept Questions Stay With Their Account Until It Is Deleted Or Permission Withdrawn")
    func testStored() async throws {
        let defaults = TestManagers.scratchDefaults("coach-kept")
        func manager() async throws -> CoachManager {
            let users = try await TestManagers.signedInUserManager(UserModel(userId: "me"))
            let manager = CoachManager(
                service: MockCoachService(), chatSyncEngine: TestManagers.collectionEngine([], key: "coach-kept"), users: users, defaults: defaults
            )
            await manager.signIn()
            return manager
        }
        let first = try await manager()
        first.keepQuestion("One")
        first.keepQuestion("Two")
        first.keepQuestion("One")
        #expect(first.keptQuestions.map(\.text) == ["One", "Two"])
        first.signOut()
        #expect(first.keptQuestions.isEmpty)

        let second = try await manager()
        #expect(second.keptQuestions.map(\.text) == ["One", "Two"])
        second.dropKeptQuestion("One")
        try await second.withdrawConsent()
        #expect(second.keptQuestions.isEmpty)
        #expect(KeptQuestionStore(defaults: defaults).questions(userId: "me").isEmpty)

        second.keepQuestion("Three")
        second.forgetKeptQuestions(userId: "me")
        #expect(KeptQuestionStore(defaults: defaults).questions(userId: "me").isEmpty)
    }
}
