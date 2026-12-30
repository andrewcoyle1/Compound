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

    /// What stands in the way of the last question, which the foot then deals with.
    enum Pause: Equatable {
        /// The day's messages are used up.
        case outForToday
        /// Too many in a minute. It goes by itself at `until`.
        case waiting(from: Date, until: Date)
        /// The chat's day is over.
        case dayEnded
        case down
        case noSignal
        /// It names something that can't wait.
        case urgent
    }

    /// The function's own limits: `COACH_DAILY_LIMIT` and `COACH_BURST_LIMIT`.
    static let perDay = 50
    static let perMinute = 5
    /// Phones treat 112 as an emergency call in any country, and pass it to the local number.
    static let emergencyCall = URL(string: "tel://112")
    /// From here down, the questions left are drawn.
    static let fewLeft = 5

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
    /// When each question went, for how long a minute's limit still holds.
    private var sentAt: [Date] = []
    private var waitTask: Task<Void, Never>?
    /// Kept on this screen, so it isn't offered straight back.
    private var keptHere: Set<String> = []
    /// The kept question is in the field, or left for later.
    private var isKeptAside = false
    /// The kept question that is in the field: it stays kept until it is sent.
    private var changing: String?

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

    private var lastUnanswered: (question: CoachMessage, why: CoachConversation.Unanswered)? {
        guard !isReadOnly, answering == nil, let last = messages.last, let why = conversation.unanswered[last.id] else { return nil }
        return (last, why)
    }

    var pause: Pause? {
        guard let why = lastUnanswered?.why else { return nil }
        switch why {
        case .stopped: return nil
        case .waiting(let from, let until): return .waiting(from: from, until: until)
        case .noSignal: return .noSignal
        case .urgent: return .urgent
        case .failed(let error):
            switch error {
            case .dailyLimitReached: return .outForToday
            case .pastDay: return .dayEnded
            case .unavailable, .failed, .tooManyAtOnce: return .down
            case .consentRequired, .premiumRequired, .notOnThisAccount: return nil
            }
        }
    }

    var pausedQuestion: String? { pause == nil ? nil : lastUnanswered?.question.text }

    var isOutForToday: Bool { interactor.coachRemainingToday == 0 }

    /// The oldest kept question, unless the last one asked needs dealing with first.
    var kept: KeptQuestion? {
        guard !isReadOnly, answering == nil, pause == nil, !isKeptAside else { return nil }
        return interactor.coachKeptQuestions.first
    }

    /// It was kept just now, or nothing can be asked until tomorrow, so asking it isn't offered.
    var isKeptWaiting: Bool {
        guard let kept else { return false }
        return isOutForToday || keptHere.contains(kept.text)
    }

    /// "Good morning" to someone who kept a question the day before.
    var keptTitle: String {
        let hour = Calendar.current.component(.hour, from: now())
        guard let kept, kept.keptAt.dayKey != now().dayKey, (4..<12).contains(hour) else {
            return String(localized: "Your question is here")
        }
        return String(localized: "Good morning")
    }

    /// "6 hours", or minutes in the last hour.
    var untilMidnight: String {
        let start = Calendar.current.startOfDay(for: now().addingDays(1))
        let minutes = max(1, Int((start.timeIntervalSince(now()) / 60).rounded(.up)))
        let isHours = minutes >= 60
        let left: Duration = .seconds(isHours ? Int((Double(minutes) / 60).rounded()) * 3600 : minutes * 60)
        return left.formatted(.units(allowed: isHours ? [.hours] : [.minutes], width: .wide))
    }

    /// Where the app itself has figures on what was asked about.
    var figuresNow: [CoachFigures] { CoachFigures.about(delegate.context) }

    /// Before the first question; and, opened from another screen, that screen's until one is asked.
    var suggestedQuestions: [String] {
        guard !isReadOnly, answering == nil, pause == nil, kept == nil, !isOutForToday else { return [] }
        let isAboutToday = delegate.context.kind == .today
        guard messages.isEmpty || (!isAboutToday && !conversation.hasAsked) else { return [] }
        return delegate.context.suggestedQuestions
    }

    /// The line under the field.
    var footnote: String {
        guard let remaining = interactor.coachRemainingToday else { return String(localized: "Can be wrong, not medical advice.") }
        if remaining == 0 { return String(localized: "A question you write now is kept for tomorrow.") }
        return String(localized: "\(remaining) left today. Can be wrong, not medical advice.")
    }

    /// Drawn after an answer when few are left, so the limit is not a surprise.
    var fewLeft: Int? {
        guard let remaining = interactor.coachRemainingToday, (1...Self.fewLeft).contains(remaining),
              !isReadOnly, answering == nil, pause == nil, kept == nil, !messages.isEmpty else { return nil }
        return remaining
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
        // A question still to be dealt with is kept rather than lost with the screen. One that was
        // about to go by itself is too: nothing is sent once the chat is out of sight.
        if pause != nil && pause != .urgent { keepLast() }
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
        guard ask(draft) else { return }
        draft = ""
        guard let changing else { return }
        // It was sent in other words, or is on screen with why it wasn't.
        interactor.coachDropKeptQuestion(changing)
        self.changing = nil
        isKeptAside = false
    }

    func onRetryPressed(_ question: CoachMessage) {
        ask(question.text, retries: question.id)
    }

    func onStopPressed() {
        interactor.trackEvent(event: Event.stopPressed(context: delegate.context))
        if let answering, let question = conversation.turns.first(where: { $0.id == answering.questionId }) {
            interactor.coachDropKeptQuestion(question.text)
        }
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
        let question = CoachMessage(id: UUID().uuidString, role: .user, text: text, createdAt: now())
        if let why = reasonToHold(text) {
            conversation.hold(question, why: why, retries: retries)
            interactor.playHaptic(option: .light)
            // Never which question, nor that it was urgent: that alone says something about them.
            if why != .urgent { interactor.trackEvent(event: Event.questionHeld) }
            return true
        }
        run += 1
        conversation.ask(question, run: run, saved: savedChat?.messages ?? [], retries: retries)
        interactor.playHaptic(option: .light)
        answer(text, isAgain: false)
        return true
    }

    /// Why a question isn't sent at all, from what the phone already knows.
    private func reasonToHold(_ text: String) -> CoachConversation.Unanswered? {
        if UrgentSymptoms.areNamed(in: text) { return .urgent }
        if conversation.chatId != now().dayKey { return .failed(.pastDay) }
        if isOutForToday { return .failed(.dailyLimitReached) }
        if interactor.isOffline { return .noSignal }
        return nil
    }

    private func answer(_ text: String, isAgain: Bool) {
        let run = run
        sentAt.append(now())
        let question = CoachQuestion(chatId: conversation.chatId, message: text, context: delegate.context, isAgain: isAgain)
        interactor.trackEvent(event: Event.sendStart(context: delegate.context, isAgain: isAgain))
        answerTask = Task {
            do {
                var isFinished = false
                for try await event in interactor.coachAsk(question) {
                    conversation.receive(event, run: run, now: now())
                    if case .finished(let answer) = event {
                        isFinished = true
                        interactor.coachDropKeptQuestion(text)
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
        let failure = conversation.fail(error, run: run, why: moreOn(error))
        guard failure != .ignored else { return }
        if case .waiting(_, let until) = pause { startWaiting(until: until) }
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

    private func moreOn(_ error: CoachError) -> CoachConversation.Unanswered? {
        switch error {
        case .tooManyAtOnce: return .waiting(from: now(), until: endOfWait)
        case .unavailable where interactor.isOffline: return .noSignal
        default: return nil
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

// MARK: - A question that can't be answered now

extension CoachPresenter {

    /// A minute after the first of the last five that went. The refused one doesn't count.
    private var endOfWait: Date {
        let went = sentAt.dropLast().suffix(Self.perMinute)
        let minute: TimeInterval = 60
        guard went.count == Self.perMinute, let first = went.first else { return now().addingTimeInterval(minute) }
        return min(max(first.addingTimeInterval(minute + 1), now().addingTimeInterval(3)), now().addingTimeInterval(minute))
    }

    private func startWaiting(until: Date) {
        waitTask?.cancel()
        waitTask = Task { [weak self] in
            guard let left = self.map({ max(0, until.timeIntervalSince($0.now())) }) else { return }
            try? await Task.sleep(for: .seconds(left))
            guard !Task.isCancelled else { return }
            self?.onWaitOver()
        }
    }

    /// The one time a question goes by itself: the person has just sent it, and is still here.
    func onWaitOver() {
        guard case .waiting(_, let until) = pause, let question = lastUnanswered?.question else { return }
        // The phone slept through it.
        guard isOnScreen, now() < until.addingTimeInterval(60) else { return keepLast() }
        ask(question.text, retries: question.id)
    }

    /// Takes the last question out of the chat, unsent.
    @discardableResult
    private func takeBackLast() -> String? {
        guard let question = lastUnanswered?.question else { return nil }
        waitTask?.cancel()
        conversation.takeBack(question.id)
        return question.text
    }

    private func keepLast() {
        guard let text = takeBackLast() else { return }
        interactor.coachKeepQuestion(text)
        keptHere.insert(text)
        isKeptAside = false
    }

    func onKeepPressed() {
        keepLast()
        interactor.trackEvent(event: Event.questionKept)
        interactor.playHaptic(option: .success)
    }

    /// On an iPad with no phone to call through.
    func onCallUnavailable() {
        router.showSimpleAlert(
            title: String(localized: "This Device Can't Call"),
            subtitle: String(localized: "Use a phone to call 112, or your local emergency number.")
        )
    }

    /// The day the open chat is about: "Tuesday".
    var chatDayName: String {
        (Date(dayKey: conversation.chatId) ?? now()).formatted(.dateTime.weekday(.wide))
    }

    func onTryAskingAgainPressed() {
        guard let question = lastUnanswered?.question else { return }
        ask(question.text, retries: question.id)
    }

    /// Back in the field, to change or to leave.
    func onDontSendPressed() {
        guard let text = takeBackLast() else { return }
        interactor.coachDropKeptQuestion(text)
        draft = text
    }

    /// The new day's chat, with the question in its field.
    func onGoOnInTodaysChatPressed() {
        guard let text = takeBackLast() else { return }
        conversation = CoachConversation(chatId: now().dayKey)
        draft = text
    }

    func onAskKeptPressed() {
        guard let kept else { return }
        keptHere.remove(kept.text)
        ask(kept.text)
    }

    /// It stays kept until it is sent.
    func onChangeKeptPressed() {
        guard let kept else { return }
        changing = kept.text
        draft = kept.text
        isKeptAside = true
    }

    func onDropKeptPressed() {
        guard let kept else { return }
        interactor.coachDropKeptQuestion(kept.text)
        interactor.playHaptic(option: .light)
    }

    func onLeaveKeptPressed() {
        isKeptAside = true
    }

    func onFiguresPressed(_ figures: CoachFigures) {
        interactor.trackEvent(event: Event.actionPressed)
        switch figures {
        case .week:
            router.showWeekStoryView(delegate: WeekStoryDelegate(week: .checkIn(weekStart: CheckInSchedule.weekStart(for: now(), calendar: .current))))
        case .weight: showMetric(.weight)
        case .expenditure: showMetric(.expenditure)
        case .steps: showMetric(.steps)
        case .exercise(let id, let name): showExercise(id: id, name: name)
        }
    }
}

/// The app's own figures on what a question was about, for when the coach can't answer it.
enum CoachFigures: Hashable {
    case week
    case weight
    case expenditure
    case steps
    case exercise(id: String, name: String?)

    static func about(_ context: CoachContext) -> [CoachFigures] {
        switch context.kind {
        case .exercise: return context.id.map { [.exercise(id: $0, name: context.title), .week] } ?? [.week, .weight]
        case .weightTrend, .nutritionDay, .expenditure: return [.weight, .expenditure]
        case .today, .session, .checkIn, .weeklyReview, .mesocycle, .muscleGroup: return [.week, .weight]
        }
    }

    var title: String {
        switch self {
        case .week: return String(localized: "Your week")
        case .weight: return String(localized: "Your weight")
        case .expenditure: return String(localized: "What you burn")
        case .steps: return String(localized: "Your steps")
        case .exercise(_, let name): return name ?? String(localized: "This lift")
        }
    }

    var detail: String {
        switch self {
        case .week: return String(localized: "what you did")
        case .weight: return String(localized: "and its trend")
        case .expenditure: return String(localized: "and how it's worked out")
        case .steps: return String(localized: "day by day")
        case .exercise: return String(localized: "every set of it")
        }
    }

    var symbol: String {
        switch self {
        case .week: return Symbol.week
        case .weight: return Symbol.scaleWeight
        case .expenditure: return Symbol.expenditure
        case .steps: return Symbol.steps
        case .exercise: return Symbol.exercise
        }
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
        case questionHeld
        case questionKept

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
            case .questionHeld: return "CoachView_Question_Held"
            case .questionKept: return "CoachView_Question_Kept"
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
