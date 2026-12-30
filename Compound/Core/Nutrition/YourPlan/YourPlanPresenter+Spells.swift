//
//  YourPlanPresenter+Spells.swift
//  Compound
//
//  What is laid over the plan for a while, and numbers of one's own.
//

import Foundation

extension YourPlanPresenter {

    private var tomorrowDate: Date { calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now())) ?? now() }

    // MARK: - What is on

    /// A break or a bigger day that is on, or about to be.
    var spell: DietPlan.Spell? { plan?.spell(from: now().dayKey) }

    /// What a break under way asks for, which is then what the page leads with.
    var breakDay: DailyMacroTarget? {
        guard stage == .plan, let spell, spell.isBreak, spell.contains(now().dayKey) else { return nil }
        return spell.days.average
    }

    var spellTitle: String {
        guard let spell else { return "" }
        if breakDay != nil { return String(localized: "On a break") }
        if spell.isBreak, let kcal = spell.days.average?.calories {
            return spell.startsOn == tomorrowDate.dayKey
                ? String(localized: "A break from tomorrow: eat \(whole(kcal))")
                : String(localized: "A break: eat \(whole(kcal))")
        }
        guard let big = biggest(in: spell) else { return "" }
        return String(localized: "\(big.name): \(whole(big.kcal))")
    }

    var spellDetail: String {
        guard let spell, let end = Date(dayKey: spell.endsOn), let back = calendar.date(byAdding: .day, value: 1, to: end),
              let usual = plan?.days.average?.calories else { return "" }
        return String(localized: "Back to \(whole(usual)) on \(day(back)), by itself.")
    }

    private func biggest(in spell: DietPlan.Spell) -> (name: String, kcal: Double)? {
        guard let most = spell.days.indices.max(by: { spell.days[$0].calories < spell.days[$1].calories }) else { return nil }
        return (calendar.weekdaySymbols[(most + 1) % 7].localizedCapitalized, spell.days[most].calories)
    }

    func whole(_ kcal: Double) -> String { Int(kcal.rounded()).formatted() }

    /// From today: the days it already had keep theirs.
    func onEndSpellPressed() async {
        guard let plan else { return }
        await keep(plan.endingSpells(before: now().dayKey), as: .spellEnded)
    }

    // MARK: - A break

    /// Eating what you burn is only a break for somebody losing.
    var canTakeBreak: Bool { plan != nil && goal?.isLosing == true && spell == nil }

    var breakSpell: DietPlan.Spell? { plan?.restSpell(burnKcal: burnKcal, from: tomorrowDate, weeks: breakWeeks, calendar: calendar) }

    var breakKcal: Int { Int((breakSpell?.days.average?.calories ?? burnKcal).rounded()) }

    var breakSubtitle: String {
        guard let goal else { return "" }
        let weeks = max(0, calendar.dateComponents([.day], from: goal.createdAt, to: now()).day ?? 0) / 7
        return weeks > 0 ? String(localized: "you've been at it for \(String(localized: "\(weeks) weeks"))") : ""
    }

    /// The day the plan is back.
    var breakEnd: Date { calendar.date(byAdding: .day, value: breakWeeks * 7, to: tomorrowDate) ?? tomorrowDate }

    var breakDetail: String {
        guard !isWeightHidden, let goal, let arrival,
              let later = calendar.date(byAdding: .day, value: breakWeeks * 7, to: arrival) else {
            return String(localized: "It starts tomorrow and ends by itself.")
        }
        return String(localized: "It ends by itself. \(weight(goal.targetWeightKg)) moves to around \(day(later)).")
    }

    func onTakeBreakPressed() async {
        guard let plan, let breakSpell else { return }
        await keep(plan.adding(breakSpell), as: .breakTaken(weeks: breakWeeks), thenBack: true)
    }

    // MARK: - One bigger day

    var canHaveBiggerDay: Bool { plan != nil && spell == nil }

    /// The next seven days, from tomorrow.
    var biggerDays: [Date] { (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: tomorrowDate) } }

    var biggerDate: Date { biggerDays.indices.contains(biggerIndex) ? biggerDays[biggerIndex] : tomorrowDate }

    func onBiggerDayPicked(_ index: Int) {
        interactor.playHaptic(option: .selection)
        biggerIndex = index
        let range = biggerScale.range
        biggerKcal = biggerKcal.map { min(max($0, range.lowerBound), range.upperBound) }
    }

    /// From the day's own target to what the other six can give, in fifties.
    var biggerScale: RulerScale {
        let usual = plan?.day(on: biggerDate, calendar: calendar)?.calories ?? 2_000
        let most = plan?.biggestDayKcal(on: biggerDate, floorKcal: floorKcal, calendar: calendar) ?? usual
        let lower = (usual / 50).rounded(.up) * 50
        return RulerScale(range: lower...max(lower + 50, (min(most, usual * 2) / 50).rounded(.down) * 50), step: 50, marksPerNumber: 5)
    }

    var biggerValue: Double {
        get { biggerKcal ?? biggerScale.value(at: biggerScale.mark(for: biggerScale.range.lowerBound + 600)) }
        set { biggerKcal = newValue }
    }

    var biggerSpell: DietPlan.Spell? {
        plan?.biggerDaySpell(on: biggerDate, kcal: biggerValue, from: tomorrowDate, floorKcal: floorKcal, calendar: calendar)
    }

    /// What each of the others gives, when it is the same for all.
    var biggerNote: String {
        guard let plan, let spell = biggerSpell else { return String(localized: "The other days are at the lowest we go. Pick a smaller one.") }
        let big = DietPlan.weekdayIndex(of: biggerDate, calendar: calendar)
        let given = plan.days.indices.filter { $0 != big }.map { plan.days[$0].calories - spell.days[$0].calories }
        guard let most = given.max(), let least = given.min() else { return "" }
        return most - least < 1
            ? String(localized: "The other days give back \(whole(most)) each")
            : String(localized: "The other days give back up to \(whole(most)) each")
    }

    func onSaveBiggerDayPressed() async {
        guard let plan, let biggerSpell else { return }
        await keep(plan.adding(biggerSpell), as: .biggerDay, thenBack: true)
    }

    // MARK: - Numbers of one's own

    var isOwn: Bool { plan?.isOwn == true }

    func onOwnOpened() {
        guard own == nil, let day = plan?.days.average ?? drafted?.days.average else { return }
        own = OwnNumbers(protein: day.proteinGrams.rounded(), carbs: day.carbGrams.rounded(), fat: day.fatGrams.rounded())
    }

    var ownDay: DailyMacroTarget {
        let own = own ?? OwnNumbers(protein: 0, carbs: 0, fat: 0)
        return DailyMacroTarget(ownProtein: own.protein, carbs: own.carbs, fat: own.fat)
    }

    /// Under the lowest the app goes, it doesn't keep them.
    var isOwnTooLow: Bool { ownDay.calories < floorKcal }

    var ownDetail: String {
        let burn = whole(burnKcal)
        let sum = YourPlanSum(burnKcal: burnKcal, days: [ownDay])
        guard !isWeightHidden, abs(sum.weeklyChangeKg) >= 0.05 else {
            return String(localized: "You burn \(burn). We'll never edit them.")
        }
        let pace = "\(rateFigure(limits.inUnit(abs(sum.weeklyChangeKg)))) \(unit.abbreviation)"
        return sum.lessKcal > 0
            ? String(localized: "You burn \(burn), so this loses about \(pace) a week. We'll never edit them.")
            : String(localized: "You burn \(burn), so this gains about \(pace) a week. We'll never edit them.")
    }

    func onUseOwnPressed() async {
        guard !isOwnTooLow, let base = plan ?? drafted else { return }
        var new = base.withDays(Array(repeating: ownDay, count: 7), burnKcal: burnKcal, now: now())
        new.isOwn = true
        new.highDays = nil
        await keep(new.replacing(plan, from: plan == nil ? now().dayKey : tomorrowDate.dayKey), as: .ownNumbers, thenBack: true)
    }

    /// Back to numbers the app works out, for the goal there is.
    func onLetAppWorkItOutPressed() async {
        let new = interactor.computeDietPlan(delegate: choices, goal: goal, expenditureKcal: burnKcal, targetKcal: nil)
        await keep(new.replacing(plan, from: tomorrowDate.dayKey), as: .ownLetGo, thenBack: true)
    }

    // MARK: - Calories only

    var isCaloriesOnly: Bool { interactor.foodLogSettings.isCaloriesOnly }

    func onCaloriesOnlyPressed() async {
        var settings = interactor.foodLogSettings
        settings.isCaloriesOnly.toggle()
        do {
            try await interactor.saveFoodLogSettings(settings)
            interactor.playHaptic(option: .selection)
        } catch {
            fail(error, title: String(localized: "Unable to Save Your Settings"))
        }
    }

    // MARK: - Keeping it

    private func keep(_ new: DietPlan, as event: Event, thenBack: Bool = false) async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await interactor.saveWholeDietPlan(new)
        } catch {
            fail(error, title: String(localized: "Unable to Save Your Plan"))
            return
        }
        interactor.trackEvent(event: event)
        interactor.playHaptic(option: .success)
        plan = new
        proposal = nil
        saved = nil
        own = nil
        settle()
        if thenBack { partDone += 1 }
    }
}

/// Grams somebody sets for themselves.
struct OwnNumbers: Equatable {
    enum Macro { case protein, carbs, fat }

    var protein: Double
    var carbs: Double
    var fat: Double

    subscript(macro: Macro) -> Double {
        get {
            switch macro {
            case .protein: return protein
            case .carbs: return carbs
            case .fat: return fat
            }
        }
        set {
            switch macro {
            case .protein: protein = newValue
            case .carbs: carbs = newValue
            case .fat: fat = newValue
            }
        }
    }
}

extension DietPlan {
    fileprivate func withDays(_ days: [DailyMacroTarget], burnKcal: Double, now: Date) -> DietPlan {
        DietPlan(
            planId: planId, userId: userId, createdAt: now, tdeeEstimate: burnKcal, preferredDiet: preferredDiet, calorieFloor: calorieFloor,
            trainingType: trainingType, calorieDistribution: CalorieDistribution.even.rawValue, proteinIntake: proteinIntake, days: days
        )
    }
}

extension FoodLogSettings {
    /// Calories, and no protein, carbs or fat anywhere food is logged or counted.
    var isCaloriesOnly: Bool {
        get { !showProteinRing && !showCarbsRing && !showFatRing && !showMacrosInTimeline && !showMacrosInLogger }
        set {
            showProteinRing = !newValue
            showCarbsRing = !newValue
            showFatRing = !newValue
            showMacrosInTimeline = !newValue
            showMacrosInLogger = !newValue
        }
    }
}
