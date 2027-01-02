//
//  CoachTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
import SwiftUI
import FirebaseFunctions
@testable import Compound

/// The AI coach on the app's side: the gate (premium, then consent), the streamed answer, what a
/// refusal does, the saved chats, its off switch, and the ways into it from other screens. The
/// function itself is tested in `functions/`.
@MainActor
struct CoachTests {

    // MARK: - Doubles

    final class Interactor: SpyGlobalInteractor, CoachInteractor {
        var isPremium = true
        var isPaywallOn = true
        var coachIsOn = true
        var coachHasConsented = true
        var coachChats: [CoachChat] = []
        var coachRemainingToday: Int?
        var currentUser: UserModel? = UserModel(userId: "me")
        var allExercises: [ExerciseModel] = []
        var activeSession: WorkoutSessionModel?
        var draftMeal: MealLogModel?
        var coachKeptQuestions: [KeptQuestion] = []

        func coachKeepQuestion(_ text: String) {
            guard !coachKeptQuestions.contains(where: { $0.text == text }) else { return }
            coachKeptQuestions.append(KeptQuestion(text: text, keptAt: .now))
        }

        func coachDropKeptQuestion(_ text: String) {
            coachKeptQuestions.removeAll { $0.text == text }
        }

        var events: [CoachStreamEvent] = [
            .text("Hello "), .text("there"), .finished(CoachAnswer(messageId: "a1", text: "Hello there", remainingToday: 49))
        ]
        var askError: Error?
        /// Leaves the answer under way.
        var neverEnds = false
        var consentError: Error?
        private(set) var asked: [CoachQuestion] = []
        private(set) var consentGiven = 0
        private(set) var consentWithdrawn = 0
        private(set) var deletedChatIds: [String] = []
        private(set) var workoutsStarted = 0
        private(set) var hasLetGo = false

        func coachChat(id: String) -> CoachChat? { coachChats.first { $0.id == id } }

        func coachSetIsOn(_ isOn: Bool) async throws { coachIsOn = isOn }

        func coachGiveConsent() async throws {
            if let consentError { throw consentError }
            consentGiven += 1
            coachHasConsented = true
        }

        func coachWithdrawConsent() async throws {
            consentWithdrawn += 1
            coachHasConsented = false
        }

        func coachDeleteChat(id: String) async throws { deletedChatIds.append(id) }

        func startBlankWorkout() async throws { workoutsStarted += 1 }
        func deleteActiveSession() throws { activeSession = nil }
        func deleteDraftMeal() throws { draftMeal = nil }

        func coachAsk(_ question: CoachQuestion) -> AsyncThrowingStream<CoachStreamEvent, Error> {
            asked.append(question)
            let events = events
            let error = askError
            let neverEnds = neverEnds
            return AsyncThrowingStream { continuation in
                continuation.onTermination = { _ in Task { @MainActor in self.hasLetGo = true } }
                if let error {
                    continuation.finish(throwing: error)
                    return
                }
                for event in events { continuation.yield(event) }
                if !neverEnds { continuation.finish() }
            }
        }
    }

    final class Router: CoachRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var shown: [String] = []
        private(set) var openedChats: [CoachDelegate] = []
        private(set) var dialogTitles: [String] = []
        private(set) var alertTitles: [String] = []

        func showPaywall(isOnboarding: Bool) { shown.append("paywall") }
        func showCoachChatsView(delegate: CoachChatsDelegate) { shown.append("chats") }
        func showCoachChatView(delegate: CoachDelegate) {
            shown.append("chat")
            openedChats.append(delegate)
        }
        func showLogWeightView() { shown.append("logWeight") }
        func showAddMealView(delegate: AddMealDelegate) { shown.append("addMeal") }
        func showWorkoutTrackerView() { shown.append("tracker") }
        func showWeekStoryView(delegate: WeekStoryDelegate) { shown.append("week") }
        func showYourPlanView(delegate: YourPlanDelegate) { shown.append("diet") }
        func showExerciseModelDetailView(delegate: ExerciseModelDetailDelegate) { shown.append("exercise") }
        func showExerciseDetailView(templateId: String, name: String, delegate: ExerciseDetailDelegate, themeColor: Color?) { shown.append("history of \(name)") }
        func showWeightTrendView(delegate: WeightTrendDelegate, themeColor: Color?) { shown.append("weight") }
        func showExpenditureDetailView(delegate: ExpenditureDetailDelegate, themeColor: Color?) { shown.append("expenditure") }
        func showStepsView(delegate: StepsDelegate, themeColor: Color?) { shown.append("steps") }
        func showSimpleAlert(title: String, subtitle: String?) { alertTitles.append(title) }
        func dismissScreen() { shown.append("dismiss") }
        func showConfirmationDialog(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) { dialogTitles.append(title) }
    }

    struct Screen {
        let presenter: CoachPresenter
        let interactor: Interactor
        let router: Router
    }

    private func makeScreen(context: CoachContext = .today, chatId: String? = nil, configure: (Interactor) -> Void = { _ in }) -> Screen {
        let interactor = Interactor()
        configure(interactor)
        let router = Router()
        let presenter = CoachPresenter(interactor: interactor, router: router, delegate: CoachDelegate(context: context, chatId: chatId))
        return Screen(presenter: presenter, interactor: interactor, router: router)
    }

    // MARK: - The gate

    /// Premium first, then consent: nothing is sent to the provider before both.
    @Test("Test The Gate Is Premium Then Consent Then Chat")
    func testGate() {
        let notPremium = makeScreen { $0.isPremium = false; $0.coachHasConsented = false }
        notPremium.presenter.onViewAppear()
        #expect(notPremium.presenter.gate == .premium)
        notPremium.presenter.onSeePlansPressed()
        #expect(notPremium.router.shown == ["paywall"])

        let noConsent = makeScreen { $0.coachHasConsented = false }
        noConsent.presenter.onViewAppear()
        #expect(noConsent.presenter.gate == .consent)

        let ready = makeScreen()
        ready.presenter.onViewAppear()
        #expect(ready.presenter.gate == .chat)
    }

    @Test("Test Agreeing Opens The Chat And Declining Closes The Coach")
    func testConsent() async {
        let screen = makeScreen { $0.coachHasConsented = false }
        screen.presenter.onViewAppear()

        screen.presenter.onConsentAccepted()

        #expect(await TestManagers.eventually { screen.presenter.gate == .chat })
        #expect(screen.interactor.consentGiven == 1)

        let declined = makeScreen { $0.coachHasConsented = false }
        declined.presenter.onConsentDeclined()
        #expect(declined.router.shown == ["dismiss"])
    }

    /// Subscribed, and the server doesn't know yet: another try, not the plans again.
    @Test("Test A Subscriber Who Is Turned Away Can Try Again")
    func testSubscriberTurnedAway() async {
        let screen = makeScreen { $0.askError = CoachError.premiumRequired }
        #expect(screen.presenter.gate == .chat)
        screen.presenter.onQuestionPressed("hi")
        #expect(await TestManagers.eventually { screen.presenter.gate == .premium })
        #expect(screen.presenter.isSubscriberTurnedAway)
        #expect(screen.presenter.draft == "hi")

        screen.presenter.onTryAgainPressed()
        #expect(screen.presenter.gate == .chat)

        let lapsed = makeScreen { $0.isPremium = false }
        #expect(!lapsed.presenter.isSubscriberTurnedAway)
    }

    // MARK: - Asking

    /// The question shows at once, the answer streams in, and both go in today's chat.
    @Test("Test A Question Is Asked In Today's Chat And Answered")
    func testAsk() async {
        let screen = makeScreen(context: CoachContext(kind: .exercise, id: "bench", title: "Bench Press"))
        screen.presenter.draft = "  Is my bench progressing?  "
        #expect(screen.presenter.canSend)

        screen.presenter.onSendPressed()

        #expect(screen.presenter.draft.isEmpty)
        #expect(screen.presenter.messages.map(\.text) == ["Is my bench progressing?"])
        #expect(await TestManagers.eventually { screen.presenter.answering == nil })
        #expect(screen.presenter.messages.map(\.text) == ["Is my bench progressing?", "Hello there"])
        #expect(screen.presenter.messages.map(\.role) == [.user, .assistant])
        #expect(screen.interactor.asked.first?.context.id == "bench")
        #expect(screen.interactor.asked.first?.chatId == Date().dayKey)
        // Tracked once the stream closes, which is after the answer shows.
        #expect(await TestManagers.eventually { screen.interactor.trackedEventNames.contains("CoachView_Send_Success") })
    }

    @Test("Test An Empty Message Is Not Sent")
    func testEmptyMessage() {
        let screen = makeScreen()
        screen.presenter.draft = "   "
        #expect(!screen.presenter.canSend)
        screen.presenter.onSendPressed()
        #expect(screen.interactor.asked.isEmpty)
    }

    @Test("Test Nothing More Is Asked While The Coach Answers")
    func testOneAtATime() async {
        let screen = makeScreen { $0.neverEnds = true; $0.events = [] }
        screen.presenter.onQuestionPressed("One")
        screen.presenter.draft = "Two"
        #expect(!screen.presenter.canSend)
        screen.presenter.onSendPressed()
        #expect(screen.presenter.draft == "Two")
        #expect(screen.presenter.messages.map(\.text) == ["One"])
        #expect(await TestManagers.eventually { !screen.interactor.asked.isEmpty })
        #expect(screen.interactor.asked.map(\.message) == ["One"])
    }

    /// The question stays where it was asked, says why it has no answer, and can be asked again.
    @Test("Test A Failed Question Stays And Is Asked Again")
    func testFailedQuestion() async throws {
        let screen = makeScreen { $0.askError = CoachError.unavailable }
        screen.presenter.onQuestionPressed("How was my week?")
        #expect(await TestManagers.eventually { screen.presenter.answering == nil })
        let question = try #require(screen.presenter.messages.first)
        #expect(screen.presenter.conversation.unanswered[question.id] == .failed(.unavailable))
        #expect(screen.interactor.playedHaptics.count == 2)

        screen.interactor.askError = nil
        screen.presenter.onRetryPressed(question)
        #expect(await TestManagers.eventually { screen.presenter.answering == nil })
        #expect(screen.presenter.messages.map(\.text) == ["How was my week?", "Hello there"])
        #expect(screen.presenter.conversation.unanswered.isEmpty)
    }

    @Test("Test A Stream That Ends With No Answer Is A Failure")
    func testNoAnswer() async {
        let screen = makeScreen { $0.events = [.text("Hel")] }
        screen.presenter.onQuestionPressed("hi")
        #expect(await TestManagers.eventually { screen.presenter.answering == nil })
        #expect(Array(screen.presenter.conversation.unanswered.values) == [.failed(.unavailable)])
    }

    @Test("Test Stop Lets Go Of The Answer")
    func testStop() async {
        let screen = makeScreen { $0.neverEnds = true; $0.events = [.text("Hel")] }
        screen.presenter.onQuestionPressed("hi")
        #expect(await TestManagers.eventually { screen.presenter.answering?.text == "Hel" })

        screen.presenter.onStopPressed()

        #expect(screen.presenter.answering == nil)
        #expect(Array(screen.presenter.conversation.unanswered.values) == [.stopped])
        #expect(await TestManagers.eventually { screen.interactor.hasLetGo })
        #expect(!screen.interactor.trackedEventNames.contains("CoachView_Send_Fail"))
    }

    /// Closing the sheet leaves the answer to finish: the server saves it.
    @Test("Test Leaving The Screen Does Not Stop The Answer")
    func testLeaving() async {
        let screen = makeScreen()
        screen.presenter.onQuestionPressed("hi")
        screen.presenter.onViewDisappear()
        #expect(await TestManagers.eventually { screen.presenter.messages.count == 2 })
    }

    @Test("Test Regenerate Asks The Last Question Again")
    func testRegenerate() async {
        let screen = makeScreen()
        #expect(!screen.presenter.canAskAgain)
        screen.presenter.onQuestionPressed("hi")
        #expect(await TestManagers.eventually { screen.presenter.canAskAgain })

        screen.interactor.events = [.finished(CoachAnswer(messageId: "a2", text: "Better", remainingToday: 48))]
        screen.presenter.onRegeneratePressed()
        #expect(await TestManagers.eventually { screen.presenter.messages.map(\.text) == ["hi", "Better"] })
        #expect(screen.interactor.asked.map(\.isAgain) == [false, true])
        #expect(screen.interactor.asked.last?.message == "hi")

        screen.interactor.askError = CoachError.unavailable
        screen.presenter.onRegeneratePressed()
        #expect(await TestManagers.eventually { screen.router.alertTitles == ["Couldn't get a new answer. Try again."] })
        #expect(screen.presenter.messages.map(\.text) == ["hi", "Better"])
    }

    /// Consent withdrawn on another device, or premium lapsed: the function refuses, and the screen
    /// goes back to the gate rather than showing an error.
    @Test("Test A Refusal For Consent Returns To The Gate")
    func testRefusalReturnsToGate() async {
        let screen = makeScreen { $0.askError = CoachError.consentRequired }
        screen.presenter.onQuestionPressed("hi")
        #expect(await TestManagers.eventually { screen.presenter.gate == .consent })
        #expect(screen.presenter.draft == "hi")

        screen.presenter.onConsentAccepted()
        #expect(await TestManagers.eventually { screen.presenter.gate == .chat })
    }

    /// The server still asks for a subscription while the app sells none. It says so under the
    /// question: no paywall, and no retry, which would be refused again.
    @Test("Test A Premium Refusal Is Said In Words While The Paywall Is Off")
    func testPremiumRefusalWithThePaywallOff() async {
        let screen = makeScreen { $0.askError = CoachError.premiumRequired; $0.isPaywallOn = false }
        screen.presenter.onQuestionPressed("hi")
        #expect(await TestManagers.eventually { screen.presenter.answering == nil })
        #expect(Array(screen.presenter.conversation.unanswered.values) == [.failed(.notOnThisAccount)])
        #expect(screen.presenter.gate == .chat)
        #expect(screen.router.shown.isEmpty)
        #expect(!CoachError.notOnThisAccount.canRetry)
        #expect(CoachError.notOnThisAccount.localizedDescription == "The coach isn't available on this account yet.")
    }

    @Test("Test Suggested Questions Show Until One Is Asked")
    func testSuggestions() async {
        let screen = makeScreen(context: CoachContext(kind: .weightTrend))
        #expect(screen.presenter.suggestedQuestions == CoachContext(kind: .weightTrend).suggestedQuestions)
        screen.presenter.onQuestionPressed(screen.presenter.suggestedQuestions[0])
        #expect(await TestManagers.eventually { screen.presenter.answering == nil })
        #expect(screen.presenter.suggestedQuestions.isEmpty)

        // Today's chat, already begun: only another screen's questions are new to it.
        let begun = CoachChat(id: Date().dayKey, title: "t", createdAt: .now, updatedAt: .now, contextKind: nil, messages: CoachChat.mocks[1].messages, day: Date().dayKey)
        #expect(makeScreen { $0.coachChats = [begun] }.presenter.suggestedQuestions.isEmpty)
        #expect(!makeScreen(context: CoachContext(kind: .exercise)) { $0.coachChats = [begun] }.presenter.suggestedQuestions.isEmpty)
    }

    /// An earlier day's chat is read, and asking goes to today's.
    @Test("Test An Earlier Chat Is Only For Reading")
    func testEarlierChat() {
        let screen = makeScreen(chatId: "chat-1") { $0.coachChats = CoachChat.mocks }
        #expect(screen.presenter.messages.count == 2)
        #expect(screen.presenter.title == "Why has my weight stalled?")
        #expect(screen.presenter.isReadOnly)
        #expect(!screen.presenter.canAskAgain)
        #expect(screen.presenter.suggestedQuestions.isEmpty)
        screen.presenter.draft = "And now?"
        screen.presenter.onSendPressed()
        #expect(screen.interactor.asked.isEmpty)

        screen.presenter.onAskInTodaysChatPressed()
        #expect(screen.router.openedChats.map(\.chatId) == [nil])
    }

    /// Left open past midnight, the server refuses the old day.
    @Test("Test A New Day Opens Its Own Chat With The Question Kept")
    func testNewDay() async {
        var now = Date().addingDays(-1)
        let interactor = Interactor()
        interactor.askError = CoachError.pastDay
        let presenter = CoachPresenter(interactor: interactor, router: Router(), delegate: CoachDelegate(), now: { now })
        now = Date()
        presenter.onQuestionPressed("hi")
        #expect(presenter.pause == .dayEnded)
        #expect(interactor.asked.isEmpty)
        presenter.onGoOnInTodaysChatPressed()
        #expect(presenter.draft == "hi")
        #expect(presenter.messages.isEmpty)
        interactor.askError = nil
        presenter.onSendPressed()
        #expect(await TestManagers.eventually { interactor.asked.count == 1 })
        #expect(interactor.asked.last?.chatId == now.dayKey)
    }

    @Test("Test The Few Messages Left Are Shown")
    func testRemaining() {
        #expect(makeScreen().presenter.footnote == "Can be wrong, not medical advice.")
        #expect(makeScreen { $0.coachRemainingToday = 38 }.presenter.footnote == "38 left today. Can be wrong, not medical advice.")

        // Drawn only when few are left, and only once something was said.
        let said = CoachChat(id: Date().dayKey, title: "t", createdAt: .now, updatedAt: .now, contextKind: nil, messages: CoachChat.mocks[1].messages, day: Date().dayKey)
        #expect(makeScreen { $0.coachRemainingToday = 6; $0.coachChats = [said] }.presenter.fewLeft == nil)
        #expect(makeScreen { $0.coachRemainingToday = 3; $0.coachChats = [said] }.presenter.fewLeft == 3)
        #expect(makeScreen { $0.coachRemainingToday = 3 }.presenter.fewLeft == nil)
        #expect(makeScreen { $0.coachRemainingToday = 0; $0.coachChats = [said] }.presenter.fewLeft == nil)
    }

    /// The conversation is health data; analytics gets the context and nothing of the text.
    @Test("Test Analytics Never Carry The Message")
    func testAnalyticsCarryNoText() async {
        let screen = makeScreen()
        screen.presenter.onQuestionPressed("My knee hurts")
        #expect(await TestManagers.eventually { screen.presenter.answering == nil })
        screen.presenter.onFeedbackPressed(isHelpful: false)

        let values = screen.interactor.lastParameters.values.flatMap { $0.values }.map { "\($0)" }
        #expect(!values.contains { $0.contains("knee") || $0.contains("Hello") })
        #expect(screen.interactor.trackedEventNames.contains("CoachView_Feedback"))
    }

    // MARK: - The buttons under an answer

    @Test("Test An Answer's Buttons Open What They Name")
    func testActions() async {
        let screen = makeScreen()
        let actions: [CoachDrawing.Action] = [
            .logWeight, .logMeal, .openCheckIn, .openDietPlan, .openMetric(.weight), .openMetric(.expenditure),
            .openMetric(.steps), .openExercise(id: "gone", name: "Bench")
        ]
        actions.forEach { screen.presenter.onActionPressed($0) }
        #expect(screen.router.shown == ["logWeight", "addMeal", "week", "diet", "weight", "expenditure", "steps", "history of Bench"])

        screen.presenter.onActionPressed(.startWorkout)
        #expect(await TestManagers.eventually { screen.router.shown.last == "tracker" })
        #expect(screen.interactor.workoutsStarted == 1)
    }

    // MARK: - The function's refusals

    @Test("Test The Function's Refusals Read As The App's")
    func testErrorMapping() {
        func error(_ code: FunctionsErrorCode, reason: String? = nil) -> NSError {
            var info: [String: Any] = [:]
            if let reason { info[FunctionsErrorDetailsKey] = ["reason": reason] }
            return NSError(domain: FunctionsErrorDomain, code: code.rawValue, userInfo: info)
        }
        #expect(ProductionCoachService.coachError(from: error(.failedPrecondition, reason: "consent")) == .consentRequired)
        #expect(ProductionCoachService.coachError(from: error(.failedPrecondition, reason: "past_day")) == .pastDay)
        #expect(ProductionCoachService.coachError(from: error(.failedPrecondition)) == .failed)
        #expect(ProductionCoachService.coachError(from: error(.resourceExhausted, reason: "burst")) == .tooManyAtOnce)
        #expect(ProductionCoachService.coachError(from: error(.invalidArgument)) == .failed)
        #expect(ProductionCoachService.coachError(from: error(.deadlineExceeded)) == .unavailable)
        #expect(ProductionCoachService.coachError(from: error(.permissionDenied, reason: "premium")) == .premiumRequired)
        #expect(ProductionCoachService.coachError(from: error(.resourceExhausted, reason: "quota")) == .dailyLimitReached)
        #expect(ProductionCoachService.coachError(from: error(.unavailable)) == .unavailable)
        #expect(ProductionCoachService.coachError(from: URLError(.notConnectedToInternet)) == .unavailable)
    }

    // MARK: - The manager

    private func makeManager(service: CoachService = MockCoachService(), chats: [CoachChat] = []) async throws -> (CoachManager, UserManager) {
        let users = try await TestManagers.signedInUserManager(UserModel(userId: "me"))
        let manager = CoachManager(service: service, chatSyncEngine: TestManagers.collectionEngine(chats, key: "coach-chats"), users: users, isReleased: true)
        await manager.signIn()
        return (manager, users)
    }

    @Test("Test Consent Is Given And Withdrawn, And Withdrawing Deletes Every Chat")
    func testManagerConsent() async throws {
        let (manager, users) = try await makeManager(chats: CoachChat.mocks)
        #expect(!manager.hasConsented)

        try await manager.giveConsent()
        #expect(await TestManagers.eventually { manager.hasConsented })
        #expect(users.privateSettings.coachConsentAt != nil)

        try await manager.withdrawConsent()
        #expect(await TestManagers.eventually { !manager.hasConsented && manager.chats.isEmpty })
        // Written as false, not removed: saves merge, so a removed field would keep its old value.
        #expect(users.privateSettings.coachConsent == false)
    }

    @Test("Test The Manager Passes The Stream On And Keeps The Day's Remaining Count")
    func testManagerAsk() async throws {
        let question = CoachQuestion(chatId: Date().dayKey, message: "hi", context: .today)
        let (manager, _) = try await makeManager(service: MockCoachService(wordDelay: .zero))
        #expect(manager.remainingToday == nil)
        var text = ""
        for try await event in manager.ask(question) {
            if case .text(let delta) = event { text += delta }
        }
        #expect(!text.isEmpty)
        #expect(manager.remainingToday == 49)

        let (limited, _) = try await makeManager(service: MockCoachService(error: .dailyLimitReached))
        await #expect(throws: CoachError.dailyLimitReached) {
            for try await _ in limited.ask(question) { }
        }
        #expect(limited.remainingToday == 0)
    }

    @Test("Test The Coach Is On Until Switched Off")
    func testManagerIsOn() async throws {
        let (manager, users) = try await makeManager()
        #expect(manager.isOn)
        try await manager.setIsOn(false)
        #expect(await TestManagers.eventually { !manager.isOn })
        #expect(users.privateSettings.coachEnabled == false)
    }

    /// No screen offers it to someone who hasn't agreed: a tap that ends in a consent screen is still an offer.
    @Test("Test The Coach Is Offered Only Once Released, Agreed To And Not Switched Off", arguments: [true, false], [true, false])
    func testIsOffered(isReleased: Bool, hasConsented: Bool) {
        #expect(CoachAccess.isOffered(isReleased: isReleased, hasConsented: hasConsented, isOn: true) == (isReleased && hasConsented))
        #expect(!CoachAccess.isOffered(isReleased: isReleased, hasConsented: hasConsented, isOn: false))
    }

    @Test("Test The Manager Offers The Coach To Nobody Until It Is Released", .enabled(if: !CoachAccess.isReleased))
    func testManagerOffersNothing() async throws {
        let (manager, _) = try await makeManager()
        try await manager.giveConsent()
        #expect(await TestManagers.eventually { manager.hasConsented })
        #expect(!manager.isOffered)
    }

    // MARK: - The settings

    @Test("Test Settings Are Where Someone Agrees To The Coach")
    func testSettingsAskForConsent() {
        let interactor = Interactor()
        interactor.coachHasConsented = false
        let router = Router()
        let presenter = CoachSettingsPresenter(interactor: interactor, router: router)
        #expect(!presenter.hasConsented)
        presenter.onConsentPressed()
        #expect(router.shown == ["chat"])
        #expect(router.openedChats.first?.showsCloseButton == false)
    }

    @Test("Test Settings Switch The Coach Off And Keep Its Chats In Reach")
    func testSettings() async {
        let interactor = Interactor()
        let router = Router()
        let presenter = CoachSettingsPresenter(interactor: interactor, router: router)
        presenter.onIsOnChanged(true)
        #expect(interactor.trackedEventNames.isEmpty)
        presenter.onIsOnChanged(false)
        #expect(await TestManagers.eventually { !presenter.isOn })
        presenter.onChatsPressed()
        #expect(router.shown == ["chats"])
    }

    // MARK: - The chat list

    @Test("Test The Chat List Opens A Chat In Its Own Context And Withdraws After Asking")
    func testChatsList() async {
        let interactor = Interactor()
        interactor.coachChats = CoachChat.mocks
        let router = Router()
        let presenter = CoachChatsPresenter(interactor: interactor, router: router, delegate: CoachChatsDelegate())

        #expect(presenter.days.flatMap(\.chats).map(\.id) == CoachChat.mocks.map(\.id))
        // One from before there was a chat a day keeps what it was opened about.
        presenter.onChatPressed(CoachChat.mocks[1])
        #expect(router.openedChats.first?.chatId == "chat-1")
        #expect(router.openedChats.first?.context.kind == .weightTrend)
        #expect(router.openedChats.first?.showsCloseButton == false)
        // A day's chat is about the day, however it began.
        presenter.onChatPressed(CoachChat.mocks[0])
        #expect(router.openedChats.last?.context.kind == .today)

        presenter.onWithdrawPressed()
        #expect(router.dialogTitles == ["Withdraw Permission?"])
        #expect(interactor.consentWithdrawn == 0)
        presenter.onWithdrawConfirmed()
        #expect(await TestManagers.eventually { interactor.consentWithdrawn == 1 })

        presenter.onDelete(CoachChat.mocks[1])
        #expect(await TestManagers.eventually { interactor.deletedChatIds == ["chat-1"] })
    }

    // MARK: - Ways in

    @Test("Test Today Opens The Coach About Today And About The Protein Gap")
    func testTodayEntry() {
        let router = TodayPresenterTests.Router()
        let presenter = TodayPresenter(interactor: TodayPresenterTests.Interactor(), router: router, defaults: TestManagers.scratchDefaults("coach"))

        presenter.onAskCoachPressed()
        presenter.onProteinGapAskCoachPressed()

        #expect(router.coachContexts.map(\.kind) == [.today, .nutritionDay])
        #expect(router.coachContexts.last?.date == Date().dayKey)
    }
}
