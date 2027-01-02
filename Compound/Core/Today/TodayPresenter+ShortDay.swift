//
//  TodayPresenter+ShortDay.swift
//  Compound
//
//  "Was that everything?", the morning after a day of food that looks short.
//

import Foundation

/// How a short day was answered, until the screen goes.
struct ShortDayDone: Equatable {
    enum Kind: Equatable {
        /// It was everything. A day under half of what they burn only counts marked as a fast.
        case everything(isMarked: Bool)
        /// Something was added: their usual meal, with its id so that it can be taken back, or what they logged.
        case added(usualMealId: String?, kcal: Double, counts: Bool)
        case leftOut
    }

    let reading: ShortDayReading
    let kind: Kind

    var canUndo: Bool {
        if case .added(let id, _, _) = kind { return id != nil }
        return true
    }

    var title: String {
        switch kind {
        case .everything: return String(localized: "Yesterday counts")
        case .added: return String(localized: "Added to yesterday")
        case .leftOut: return String(localized: "Yesterday is left out")
        }
    }

    var detail: String {
        switch kind {
        case .everything: return String(localized: "as you logged it")
        case .added(_, let kcal, true): return String(localized: "\(Format.kcal(kcal)), and it counts")
        case .added(_, let kcal, false): return String(localized: "\(Format.kcal(kcal)), too little to count yet")
        case .leftOut: return String(localized: "Your averages skip it")
        }
    }
}

extension TodayPresenter {

    /// A day begins at four, as Today's meals do. Before that, last night isn't over.
    private static let firstHour = 4

    /// Yesterday, when it looks short and nobody has said anything about it.
    var shortDay: ShortDayReading? {
        _ = defaultsRevision
        let calendar = Calendar.current
        let now = now()
        guard shortDayDone == nil, let answers = shortDayAnswers, !isTrainingOnly, interactor.openLoggingBreak == nil,
              interactor.nutritionStrategySettings.partialLoggingEnabled,
              calendar.component(.hour, from: now) >= Self.firstHour, !weekStoryAsksToday,
              let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now)),
              !answers.isAnswered(yesterday.dayKey), !answers.restsQuestion(about: yesterday) else { return nil }
        return ShortDayReading.make(
            day: yesterday, meals: interactor.userMeals, foodDays: interactor.foodDays,
            target: interactor.currentDietPlan?.target(on: yesterday)?.calories
        )
    }

    private var shortDayAnswers: ShortDayAnswers? {
        interactor.userId.map { ShortDayAnswers(defaults: defaults, userId: $0) }
    }

    /// The morning the check-in comes due, its own question covers yesterday. One left for later in the week
    /// doesn't keep this one quiet.
    private var weekStoryAsksToday: Bool {
        dueCheckInWeekStart != nil
            && Calendar.current.component(.weekday, from: now()) == interactor.nutritionStrategySettings.checkInWeekday
    }

    func onShortDayShown(_ reading: ShortDayReading) {
        shortDayAnswers?.markShown(reading.dayKey)
    }

    // MARK: - Answers

    func onShortDayEverythingPressed(_ reading: ShortDayReading) async {
        interactor.trackEvent(event: Event.shortDayEverythingPressed)
        var isMarked = false
        if case .half = interactor.foodDays.day(reading.day) { isMarked = true }
        await answerShortDay(reading, .yes) {
            if isMarked { try await self.annotate(reading, isFast: true) }
            return .everything(isMarked: isMarked)
        }
    }

    func onShortDayMissedPressed(_ reading: ShortDayReading) {
        interactor.trackEvent(event: Event.shortDayMissedPressed)
        shortDayOpensLog = false
        router.showShortDayView(presenter: self, reading: reading) { [weak self] in
            self?.onShortDaySheetGone(reading)
        }
    }

    func onAddUsualMealPressed(_ reading: ShortDayReading) async {
        guard let usual = reading.usualMeal, let userId = interactor.userId else { return }
        interactor.trackEvent(event: Event.shortDayUsualAdded)
        await answerShortDay(reading, .missed) {
            let meal = usual.logged(authorId: userId, dayKey: reading.dayKey)
            try await self.interactor.saveMeal(meal)
            return self.added(reading, usualMealId: meal.mealId, kcal: reading.kcal + usual.figures.calories)
        }
    }

    func onLeaveShortDayOutPressed(_ reading: ShortDayReading) async {
        interactor.trackEvent(event: Event.shortDayLeftOut)
        await answerShortDay(reading, .missed) {
            try await self.annotate(reading, isPartial: true)
            return .leftOut
        }
    }

    /// The logger opens once the sheet is gone: two can't be up at once.
    func onLogShortDayPressed() {
        interactor.trackEvent(event: Event.shortDayLogPressed)
        shortDayOpensLog = true
    }

    private func onShortDaySheetGone(_ reading: ShortDayReading) {
        guard shortDayOpensLog, let userId = interactor.userId else { return }
        shortDayOpensLog = false
        let noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: reading.day) ?? reading.day
        let meal = MealLogModel(authorId: userId, dayKey: reading.dayKey, date: reading.usualMeal?.date ?? noon, items: [])
        logMeal(meal) { [weak self] _ in self?.onShortDayLogged(reading) }
    }

    private func onShortDayLogged(_ reading: ShortDayReading) {
        let total = (try? interactor.getDailyTotals(dayKey: reading.dayKey))?.calories ?? reading.kcal
        shortDayAnswers?.save(.missed, for: reading.dayKey)
        shortDayDone = ShortDayDone(reading: reading, kind: added(reading, usualMealId: nil, kcal: total))
    }

    func onShortDayUndoPressed(_ done: ShortDayDone) async {
        guard !isAnsweringShortDay, let userId = interactor.userId else { return }
        isAnsweringShortDay = true
        defer { isAnsweringShortDay = false }
        interactor.trackEvent(event: Event.shortDayUndone)
        do {
            switch done.kind {
            case .everything(let isMarked): if isMarked { try await annotate(done.reading) }
            case .leftOut: try await annotate(done.reading)
            case .added(let id, _, _):
                guard let id else { return }
                try await interactor.deleteMealAndSync(id: id, dayKey: done.reading.dayKey, authorId: userId)
            }
        } catch {
            failShortDay(error)
            return
        }
        shortDayAnswers?.clear(done.reading.dayKey)
        shortDayDone = nil
    }

    // MARK: - Saving

    private func answerShortDay(
        _ reading: ShortDayReading, _ answer: ShortFoodDay.Answer, _ save: () async throws -> ShortDayDone.Kind
    ) async {
        guard !isAnsweringShortDay else { return }
        isAnsweringShortDay = true
        defer { isAnsweringShortDay = false }
        do {
            let kind = try await save()
            shortDayAnswers?.save(answer, for: reading.dayKey)
            shortDayDone = ShortDayDone(reading: reading, kind: kind)
            interactor.playHaptic(option: .success)
        } catch {
            failShortDay(error)
        }
    }

    private func failShortDay(_ error: Error) {
        interactor.trackEvent(event: Event.shortDayFail(error: error))
        router.showFailure(String(localized: "Unable to Save Your Answer"), error: error)
    }

    /// With neither flag the day goes back to saying nothing.
    private func annotate(_ reading: ShortDayReading, isPartial: Bool = false, isFast: Bool = false) async throws {
        try await interactor.saveNutritionDayAnnotations([
            NutritionDayAnnotation(
                dayKey: reading.dayKey, authorId: interactor.userId ?? "", isPartiallyLogged: isPartial, isFastingDay: isFast
            )
        ])
    }

    private func added(_ reading: ShortDayReading, usualMealId: String?, kcal: Double) -> ShortDayDone.Kind {
        let least = ExpenditureEngine.Constants.partialDayFraction * interactor.foodDays.expenditure(reading.day)
        return .added(usualMealId: usualMealId, kcal: kcal, counts: kcal >= least)
    }
}
