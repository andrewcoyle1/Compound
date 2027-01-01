//
//  TodayPresenter+SetUp.swift
//  Compound
//
//  Setting up, a plate at a time, on the day itself; what was picked on the first screen; and the offer
//  of an account once there is something to lose.
//

import Foundation

extension TodayPresenter {

    // MARK: - Setting up

    /// Nil once it is finished, which is kept on the profile.
    var setUp: SetUpProgress? {
        guard let user = interactor.currentUser, !user.didCompleteOnboarding else { return nil }
        _ = defaultsRevision
        return SetUpProgress(
            user: user,
            hasGoal: interactor.currentGoal?.status == .active,
            hasPlan: interactor.activeMesocycle != nil,
            hasPickedFood: interactor.currentDietPlan != nil && defaults.bool(forKey: SetUpProgress.foodKey(user.userId)),
            isTrainingOnly: isTrainingOnly
        )
    }

    /// Put off this often, the day no longer opens on it. Compound's own choice.
    static let timesPutOff = 2

    private var daysPutOff: [String] {
        guard let userId = interactor.userId else { return [] }
        _ = defaultsRevision
        return defaults.stringArray(forKey: SetUpProgress.laterKey(userId)) ?? []
    }

    /// Not while a workout is under way.
    var opensSetUp: Bool {
        guard interactor.activeSession == nil else { return false }
        let days = daysPutOff
        return setUp != nil && days.count < Self.timesPutOff && !days.contains(now().dayKey)
    }

    /// The one asked about: tapped, else the next.
    func shownPlate(of setUp: SetUpProgress) -> SetUpPlate { pickedPlate ?? setUp.next ?? setUp.offered.first ?? .you }

    func onPlatePicked(_ id: Int) { pickedPlate = SetUpPlate(rawValue: id) }

    func onSetUpPressed(_ plate: SetUpPlate) {
        guard let userId = interactor.userId else { return }
        interactor.trackEvent(eventName: "TodayView_SetUp_Pressed", parameters: ["plate": plate.eventName], type: .analytic)
        // Back here, the next one is asked about.
        pickedPlate = nil
        switch plate {
        case .you: router.showAboutYouView()
        case .goal: router.showYourPlanView(delegate: YourPlanDelegate(opensGoal: true, needsGoal: true))
        case .gym: router.showGymPickView()
        case .plan: router.showMesocycleLibraryView(delegate: MesocycleLibraryDelegate(isPicking: true))
        case .food:
            defaults.set(true, forKey: SetUpProgress.foodKey(userId))
            defaultsRevision += 1
            router.showYourPlanView(delegate: YourPlanDelegate(opensSplit: true))
        }
    }

    func onSetUpLaterPressed() {
        guard let userId = interactor.userId else { return }
        interactor.trackEvent(eventName: "TodayView_SetUp_Later", parameters: nil, type: .analytic)
        let days = daysPutOff
        if !days.contains(now().dayKey) {
            defaults.set(days + [now().dayKey], forKey: SetUpProgress.laterKey(userId))
        }
        picked = nil
        defaultsRevision += 1
    }

    // MARK: - Only here to train

    /// The plates that are about food and weight, and nothing else.
    func offersTrainingOnly(on plate: SetUpPlate) -> Bool { !isTrainingOnly && !SetUpPlate.forTraining.contains(plate) }

    func onTrainingOnlyPressed() {
        interactor.trackEvent(eventName: "TodayView_TrainingOnly_On", parameters: nil, type: .analytic)
        isTrainingOnly = true
        pickedPlate = nil
        picked = nil
        interactor.playHaptic(option: .selection)
        Task { await interactor.setTrainingOnly(true) }
    }

    static func foodOffHiddenKey(_ userId: String) -> String { "today_food_off_hidden_\(userId)" }

    /// Says where food went, until it is hidden.
    var showsFoodOff: Bool {
        guard isTrainingOnly, let userId = interactor.userId else { return false }
        _ = defaultsRevision
        return !defaults.bool(forKey: Self.foodOffHiddenKey(userId))
    }

    func onFoodOffPressed() { router.showTrainingOnlyView() }

    func onFoodOffHidden() {
        guard let userId = interactor.userId else { return }
        defaults.set(true, forKey: Self.foodOffHiddenKey(userId))
        defaultsRevision += 1
    }

    /// Every plate there is to put on is on.
    func onSetUpDonePressed() async {
        do {
            try await interactor.saveOnboardingComplete()
            interactor.trackEvent(eventName: "TodayView_SetUp_Complete", parameters: nil, type: .analytic)
            interactor.playHaptic(option: .success)
            picked = nil
        } catch {
            interactor.trackEvent(eventName: "TodayView_SetUp_Complete_Fail", parameters: error.eventParameters, type: .severe)
            router.showAlert(title: String(localized: "Unable to Save"), error: error)
        }
    }

    /// What the bar now does: today's calories, and the next workout.
    var loadedRows: [StageRows.Row] {
        var rows: [StageRows.Row] = []
        if !isTrainingOnly, let calories = nutritionTarget?.calories, calories > 0 {
            rows.append(StageRows.Row(id: 0, name: String(localized: "Eat today"), value: Format.kcal(calories)))
        }
        if let workout = todaysWorkoutTemplate {
            rows.append(StageRows.Row(id: 1, name: String(localized: "Next up"), value: workout.name))
        }
        return rows
    }

    // MARK: - The first screen

    /// Opens what was picked there, once. Whether there was anything to open.
    func openFirstLog() -> Bool {
        switch interactor.takeFirstLog() {
        case .workout: onStartEmptyWorkoutPressed()
        case .meal: onLogMealPressed()
        case .weight: onLogWeightPressed()
        case .look, nil: return false
        }
        return true
    }

    // MARK: - An account

    // Compound's own choices: enough logged to miss, and asked twice at most. After that it is in Settings.
    static let logsBeforeAccount = 2
    static let daysBetweenOffers = 7
    static let accountOffers = 2

    static func accountOffersKey(_ userId: String) -> String { "today_account_offers_\(userId)" }

    private var accountOffersAnswered: [Date] {
        guard let userId = interactor.userId else { return [] }
        _ = defaultsRevision
        return defaults.array(forKey: Self.accountOffersKey(userId)) as? [Date] ?? []
    }

    /// Never in the middle of a workout.
    var offersAccount: Bool {
        guard interactor.currentUser?.isAnonymous == true, interactor.activeSession == nil else { return false }
        let answered = accountOffersAnswered
        guard answered.count < Self.accountOffers else { return false }
        if let last = answered.max(), now().timeIntervalSince(last) < Double(Self.daysBetweenOffers) * 86_400 { return false }
        let workouts = interactor.workoutSessions.filter { $0.isFinishedWorkout && $0.authorId == interactor.userId }.count
        let days = Set(interactor.userMeals.map(\.dayKey)).count
        return max(workouts, days) >= Self.logsBeforeAccount
    }

    func onAccountOfferPressed() {
        interactor.trackEvent(eventName: "TodayView_AccountOffer_Pressed", parameters: nil, type: .analytic)
        answerAccountOffer()
        router.showAuthView()
    }

    func onAccountOfferDismissed() {
        interactor.trackEvent(eventName: "TodayView_AccountOffer_Dismissed", parameters: nil, type: .analytic)
        answerAccountOffer()
    }

    private func answerAccountOffer() {
        guard let userId = interactor.userId else { return }
        defaults.set(accountOffersAnswered + [now()], forKey: Self.accountOffersKey(userId))
        defaultsRevision += 1
    }
}
