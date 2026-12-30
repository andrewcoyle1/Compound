//
//  CoachPresenter.swift
//  Compound
//

import SwiftUI

@Observable
@MainActor
class CoachPresenter {

    let interactor: CoachInteractor
    let router: CoachRouter
    let delegate: CoachDelegate

    enum Gate: Equatable {
        case premium
        case consent
        case chat
    }

    /// The fewest messages left for the day that is not worth saying.
    static let plentyLeft = 11

    private(set) var conversation: CoachConversation
    private(set) var isGivingConsent = false
    var draft = ""

    /// Decided on opening. A chat left open past midnight finds out from the server, which knows
    /// the user's day.
    let isReadOnly: Bool

    private let now: () -> Date
    private var run = 0
    private var answerTask: Task<Void, Never>?
    private var isOnScreen = true

    init(interactor: CoachInteractor, router: CoachRouter, delegate: CoachDelegate, now: @escaping () -> Date = { Date() }) {
        self.interactor = interactor
        self.router = router
        self.delegate = delegate
        self.now = now
        let today = now().dayKey
        conversation = CoachConversation(chatId: delegate.chatId ?? today)
        isReadOnly = delegate.chatId != nil && delegate.chatId != today
    }

    // MARK: - What is shown

    /// Premium first, then consent: nothing is sent to the provider before both. A refusal from the
    /// server counts too, because consent can be withdrawn on another device.
    var gate: Gate {
        if !interactor.isPremium || conversation.gate == .premium { return .premium }
        if !interactor.coachHasConsented || conversation.gate == .consent { return .consent }
        return .chat
    }

    /// The server can be a few minutes behind the store, so a subscriber is asked to try again.
    var isSubscriberTurnedAway: Bool { isPremium }

    var isPremium: Bool { interactor.isPremium }

    private var savedChat: CoachChat? { interactor.coachChat(id: conversation.chatId) }

    var title: String {
        guard gate == .chat, isReadOnly, let chat = savedChat else { return String(localized: "Coach") }
        return chat.day.flatMap { Date(dayKey: $0) }?.formatted(date: .long, time: .omitted) ?? chat.title
    }

    var messages: [CoachMessage] {
        conversation.messages(saved: savedChat?.messages ?? [])
    }

    var answering: CoachConversation.Answering? { conversation.answering }

    /// Before the first question; and, opened from another screen, that screen's until one is asked.
    var suggestedQuestions: [String] {
        guard !isReadOnly, answering == nil else { return [] }
        let isAboutToday = delegate.context.kind == .today
        guard messages.isEmpty || (!isAboutToday && !conversation.hasAsked) else { return [] }
        return delegate.context.suggestedQuestions
    }

    /// Shown when few are left, so the limit is not a surprise.
    var remainingText: String? {
        guard let remaining = interactor.coachRemainingToday, remaining < Self.plentyLeft else { return nil }
        return String(localized: "\(remaining) coach messages left today")
    }

    var canSend: Bool {
        answering == nil && !isReadOnly && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var canAskAgain: Bool {
        !isReadOnly && answering == nil && CoachConversation.lastExchange(in: messages) != nil
    }

    // MARK: - Lifecycle

    func onViewAppear() {
        isOnScreen = true
        interactor.trackScreenEvent(event: Event.onAppear(context: delegate.context))
    }

    /// The answer under way goes on: the saved chat will have it.
    func onViewDisappear() {
        isOnScreen = false
        interactor.trackEvent(event: Event.onDisappear)
    }

    // MARK: - Gates

    func onSeePlansPressed() {
        interactor.trackEvent(event: Event.seePlansPressed)
        router.showPaywall(isOnboarding: false)
    }

    func onTryAgainPressed() {
        conversation.passGate()
    }

    /// Subscribing opens the chat that the server had refused.
    func onPremiumChanged(isPremium: Bool) {
        if isPremium { conversation.passGate() }
    }

    func onConsentAccepted() {
        guard !isGivingConsent else { return }
        isGivingConsent = true
        interactor.trackEvent(event: Event.consentStart)
        Task {
            defer { isGivingConsent = false }
            do {
                try await interactor.coachGiveConsent()
                interactor.trackEvent(event: Event.consentSuccess)
                interactor.playHaptic(option: .success)
                conversation.passGate()
            } catch {
                interactor.trackEvent(event: Event.consentFail(error: error))
                router.showFailure(String(localized: "Unable to Save Your Choice"), error: error)
            }
        }
    }

    func onConsentDeclined() {
        interactor.trackEvent(event: Event.consentDeclined)
        router.dismissScreen()
    }

    // MARK: - Asking

    /// A question the coach offered.
    func onQuestionPressed(_ question: String) {
        ask(question)
    }

    func onSendPressed() {
        let text = draft
        if ask(text) { draft = "" }
    }

    func onRetryPressed(_ question: CoachMessage) {
        ask(question.text, retries: question.id)
    }

    func onStopPressed() {
        interactor.trackEvent(event: Event.stopPressed(context: delegate.context))
        conversation.stop()
        answerTask?.cancel()
        answerTask = nil
    }

    /// Asks for another answer in place of the last.
    func onRegeneratePressed() {
        guard canAskAgain, let last = CoachConversation.lastExchange(in: messages) else { return }
        run += 1
        conversation.askAgain(last.question, inPlaceOf: last.answer.id, run: run, saved: savedChat?.messages ?? [])
        answer(last.question.text, isAgain: true)
    }

    /// Only which it was, never the answer.
    func onFeedbackPressed(isHelpful: Bool) {
        interactor.trackEvent(event: Event.feedback(context: delegate.context, isHelpful: isHelpful))
        router.showSimpleAlert(title: String(localized: "Thanks for the feedback"), subtitle: nil)
    }

    @discardableResult
    private func ask(_ text: String, retries: String? = nil) -> Bool {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, answering == nil, !isReadOnly else { return false }
        run += 1
        let question = CoachMessage(id: UUID().uuidString, role: .user, text: text, createdAt: now())
        conversation.ask(question, run: run, saved: savedChat?.messages ?? [], retries: retries)
        interactor.playHaptic(option: .light)
        answer(text, isAgain: false)
        return true
    }

    private func answer(_ text: String, isAgain: Bool) {
        let run = run
        let question = CoachQuestion(chatId: conversation.chatId, message: text, context: delegate.context, isAgain: isAgain)
        interactor.trackEvent(event: Event.sendStart(context: delegate.context, isAgain: isAgain))
        answerTask = Task {
            do {
                var isFinished = false
                for try await event in interactor.coachAsk(question) {
                    conversation.receive(event, run: run, now: now())
                    if case .finished(let answer) = event {
                        isFinished = true
                        announce(answer, run: run)
                    }
                }
                guard isFinished else { throw CoachError.unavailable }
                interactor.trackEvent(event: Event.sendSuccess)
            } catch {
                onAnswerFailed(error as? CoachError ?? .unavailable, run: run)
            }
        }
    }

    private func announce(_ answer: CoachAnswer, run: Int) {
        guard isOnScreen, run == self.run else { return }
        AccessibilityNotification.Announcement(String(localized: "Coach: \(CoachMarkdown.plainText(answer.text))")).post()
    }

    private func onAnswerFailed(_ error: CoachError, run: Int) {
        // With no plans to offer, the refusal is said in words instead of opening the paywall.
        let error = error == .premiumRequired && !interactor.isPaywallOn ? .notOnThisAccount : error
        let failure = conversation.fail(error, run: run, today: now().dayKey)
        guard failure != .ignored else { return }
        interactor.trackEvent(event: Event.sendFail(error: error))
        if case .returned(let question) = failure { draft = question }
        guard isOnScreen else { return }
        interactor.playHaptic(option: .error)
        if failure == .oldAnswerKept {
            router.showSimpleAlert(
                title: String(localized: "Couldn't get a new answer. Try again."),
                subtitle: error.canRetry ? nil : error.localizedDescription
            )
        }
    }

    // MARK: - Moving around

    func onChatsPressed() {
        interactor.trackEvent(event: Event.chatsPressed)
        router.showCoachChatsView(delegate: CoachChatsDelegate(context: delegate.context))
    }

    func onAskInTodaysChatPressed() {
        router.showCoachChatView(delegate: CoachDelegate(context: delegate.context, showsCloseButton: false))
    }

    func onClosePressed() {
        router.dismissScreen()
    }
}

// MARK: - The buttons under an answer

extension CoachPresenter {

    func onActionPressed(_ action: CoachDrawing.Action) {
        interactor.trackEvent(event: Event.actionPressed)
        switch action {
        case .logWeight: router.showLogWeightView()
        case .logMeal: logMeal()
        case .startWorkout: startWorkout()
        case .openCheckIn:
            router.showWeekStoryView(delegate: WeekStoryDelegate(week: .checkIn(weekStart: CheckInSchedule.weekStart(for: now(), calendar: .current))))
        case .openDietPlan: router.showYourPlanView(delegate: YourPlanDelegate())
        case .openExercise(let id, let name): showExercise(id: id, name: name)
        case .openMetric(let metric): showMetric(metric)
        }
    }

    private func showMetric(_ metric: CoachDrawing.OpenMetric) {
        switch metric {
        case .weight: router.showWeightTrendView(delegate: WeightTrendDelegate(), themeColor: Color.Metric.scaleWeight)
        case .expenditure: router.showExpenditureDetailView(delegate: ExpenditureDetailDelegate(), themeColor: Color.Metric.expenditure)
        case .steps: router.showStepsView(delegate: StepsDelegate(), themeColor: Color.Metric.steps)
        }
    }

    /// One since deleted from the library still has its history.
    private func showExercise(id: String, name: String?) {
        if let exercise = interactor.allExercises.first(where: { $0.id == id }) {
            router.showExerciseModelDetailView(delegate: ExerciseModelDetailDelegate(exerciseModel: exercise))
        } else {
            router.showExerciseDetailView(
                templateId: id, name: name ?? String(localized: "Exercise"),
                delegate: ExerciseDetailDelegate(), themeColor: Color.Metric.exercises
            )
        }
    }

    private func logMeal() {
        guard let userId = interactor.currentUser?.userId else { return }
        let newMeal = MealLogModel(authorId: userId, dayKey: now().dayKey, date: now(), items: [])
        guard let draftMeal = interactor.draftMeal else {
            router.showAddMealView(delegate: AddMealDelegate(mealLog: newMeal))
            return
        }
        router.showDraftMealDialog(
            onContinue: { [weak self] in
                Task { @MainActor in self?.router.showAddMealView(delegate: AddMealDelegate(mealLog: draftMeal)) }
            },
            onStartNew: { [weak self] in
                Task { @MainActor in
                    guard let self else { return }
                    do {
                        try self.interactor.deleteDraftMeal()
                    } catch {
                        self.interactor.trackEvent(event: Event.actionFail(error: error))
                    }
                    self.router.showAddMealView(delegate: AddMealDelegate(mealLog: newMeal))
                }
            }
        )
    }

    private func startWorkout() {
        guard interactor.activeSession != nil else {
            Task { await startBlankWorkout() }
            return
        }
        router.showActiveWorkoutAlert(
            onResume: { [weak self] in
                Task { @MainActor in self?.router.showWorkoutTrackerView() }
            },
            onReplace: { [weak self] in
                Task { @MainActor in
                    guard let self else { return }
                    do {
                        try self.interactor.deleteActiveSession()
                    } catch {
                        self.interactor.trackEvent(event: Event.actionFail(error: error))
                    }
                    await self.startBlankWorkout()
                }
            }
        )
    }

    private func startBlankWorkout() async {
        do {
            try await interactor.startBlankWorkout()
            router.showWorkoutTrackerView()
        } catch {
            interactor.trackEvent(event: Event.actionFail(error: error))
            router.showSimpleAlert(title: String(localized: "Could Not Start Workout"), subtitle: String(localized: "Please try again."))
        }
    }
}

extension CoachPresenter {

    enum Event: LoggableEvent {
        case onAppear(context: CoachContext)
        case onDisappear
        case seePlansPressed
        case consentStart
        case consentSuccess
        case consentFail(error: Error)
        case consentDeclined
        case sendStart(context: CoachContext, isAgain: Bool)
        case sendSuccess
        case sendFail(error: CoachError)
        case stopPressed(context: CoachContext)
        case feedback(context: CoachContext, isHelpful: Bool)
        case actionPressed
        case actionFail(error: Error)
        case chatsPressed

        var eventName: String {
            switch self {
            case .onAppear: return "CoachView_Appear"
            case .onDisappear: return "CoachView_Disappear"
            case .seePlansPressed: return "CoachView_SeePlans_Press"
            case .consentStart: return "CoachView_Consent_Start"
            case .consentSuccess: return "CoachView_Consent_Success"
            case .consentFail: return "CoachView_Consent_Fail"
            case .consentDeclined: return "CoachView_Consent_Declined"
            case .sendStart: return "CoachView_Send_Start"
            case .sendSuccess: return "CoachView_Send_Success"
            case .sendFail: return "CoachView_Send_Fail"
            case .stopPressed: return "CoachView_Stop_Press"
            case .feedback: return "CoachView_Feedback"
            case .actionPressed: return "CoachView_Action_Press"
            case .actionFail: return "CoachView_Action_Fail"
            case .chatsPressed: return "CoachView_Chats_Press"
            }
        }

        /// Never the message text: the conversation is the user's health data.
        var parameters: [String: Any]? {
            switch self {
            case .onAppear(let context), .stopPressed(let context): return ["context": context.kind.rawValue]
            case .sendStart(let context, let isAgain): return ["context": context.kind.rawValue, "regenerate": isAgain]
            case .feedback(let context, let isHelpful): return ["context": context.kind.rawValue, "rating": isHelpful ? "up" : "down"]
            case .sendFail(let error): return ["reason": "\(error)"]
            case .consentFail(let error), .actionFail(let error): return error.eventParameters
            default: return nil
            }
        }

        var type: LogType {
            switch self {
            case .consentFail: return .severe
            case .sendFail, .actionFail: return .warning
            default: return .analytic
            }
        }
    }
}
