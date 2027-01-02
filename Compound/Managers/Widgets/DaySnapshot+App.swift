//
//  DaySnapshot+App.swift
//  Compound
//
//  The app's side of the What's Next widget: writing its snapshot when the app goes to the background, and saving
//  the meal that its button logs.
//

import UIKit

extension DaySnapshot.MealTime {
    /// Nil for a snack.
    init?(_ name: MealName) {
        self.init(rawValue: name.rawValue)
    }

    var mealName: MealName {
        switch self {
        case .breakfast: .breakfast
        case .lunch: .lunch
        case .dinner: .dinner
        }
    }

    /// A dinner after ten is still dinner.
    static func logged(at date: Date, calendar: Calendar) -> DaySnapshot.MealTime? {
        let lateDinner = dinner.hours.upperBound..<24
        return lateDinner.contains(calendar.component(.hour, from: date)) ? .dinner : Self(MealName(at: date, calendar: calendar))
    }
}

extension DaySnapshot {

    /// How often a meal must have been eaten to be offered, and the days read to tell which meals somebody logs.
    /// Compound's own choices.
    static let fewestTimes = 3
    static let usualMealsShown = 2
    static let habitDays = 14

    /// What was asked for about reminders, which the widget keeps to.
    struct Quiet {
        var weighIn = WeighInReminder()
        var foodDayOff: Int?
        var until: Date?
        var isTrainingOnly = false
    }

    /// `picture` gives a food's drawing, as the name of the widget's file.
    static func make(
        meals: [MealLogModel],
        measurements: [BodyMeasurementEntry],
        plan: DietPlan?,
        weightUnit: WeightUnitPreference,
        quiet: Quiet,
        previous: DaySnapshot? = nil,
        now: Date = Date(),
        calendar: Calendar = .current,
        picture: (MealItemModel) -> String? = { _ in nil }
    ) -> DaySnapshot {
        let today = calendar.startOfDay(for: now)
        let eaten = meals.filter { calendar.isDate($0.date, inSameDayAs: now) && !$0.items.isEmpty }
        let totals = MealLogManager.totals(of: eaten)
        // A day's total from Apple Health isn't any one meal.
        let times = Set(eaten.filter { !$0.isHealthKitImport }.compactMap { MealTime.logged(at: $0.date, calendar: calendar) })
        let weighIns = measurements.filter { $0.deletedAt == nil && $0.weightKg != nil }
        let week = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? today

        var snapshot = DaySnapshot(day: today)
        snapshot.eatenCalories = totals.calories
        snapshot.eatenProtein = totals.proteinGrams
        snapshot.loggedMeals = MealTime.allCases.filter(times.contains)
        snapshot.hasEaten = !eaten.isEmpty
        if let plan {
            snapshot.targets = (0..<7).map { ahead in
                calendar.date(byAdding: .day, value: ahead, to: today).flatMap { plan.day(on: $0, calendar: calendar) }
                    .map { Target(calories: $0.calories, protein: $0.proteinGrams) }
            }
        }
        for time in MealTime.allCases {
            let usual = Tray.usualMeals(meals, name: time.mealName, before: now, calendar: calendar)
                .filter { $0.times >= fewestTimes }.prefix(usualMealsShown)
                .compactMap { UsualMeal($0, picture: picture) }
            if !usual.isEmpty { snapshot.usualMeals[time] = usual }
        }
        snapshot.habitualMeals = habitual(meals, before: today, calendar: calendar)
        snapshot.weighInDays = Set(weighIns.filter { $0.date >= week }.map { calendar.startOfDay(for: $0.date) }).sorted()
        snapshot.hasEverWeighedIn = !weighIns.isEmpty
        snapshot.enoughWeighIns = Habit.enoughWeighIns
        snapshot.stopsAtEnough = quiet.weighIn.stopsAtEnough
        snapshot.skipsWeekends = quiet.weighIn.skipsWeekends
        snapshot.weight = weighIns.filter { calendar.isDate($0.date, inSameDayAs: now) }.max { $0.date < $1.date }?.weightKg
            .map { Format.weight(kg: $0, unit: weightUnit) }
        snapshot.dayOff = quiet.foodDayOff
        snapshot.quietUntil = quiet.until
        snapshot.isTrainingOnly = quiet.isTrainingOnly
        // Undo outlives opening the app, unless the meal was deleted in it.
        if let log = previous?.lastLog, meals.contains(where: { $0.mealId == log.mealId }) { snapshot.lastLog = log }
        return snapshot
    }

    /// The meals logged on most of the days of the last two weeks that have any.
    private static func habitual(_ meals: [MealLogModel], before today: Date, calendar: Calendar) -> [MealTime] {
        guard let first = calendar.date(byAdding: .day, value: -habitDays, to: today) else { return [] }
        let recent = meals.filter { $0.date >= first && $0.date < today && !$0.items.isEmpty && !$0.isHealthKitImport }
        let days = Dictionary(grouping: recent) { calendar.startOfDay(for: $0.date) }
            .mapValues { Set($0.compactMap { MealTime.logged(at: $0.date, calendar: calendar) }) }
        return MealTime.allCases.filter { time in days.values.count { $0.contains(time) } * 2 > days.count }
    }
}

extension DaySnapshot.UsualMeal {
    init?(_ meal: Tray.UsualMeal, picture: (MealItemModel) -> String?) {
        guard let items = try? JSONEncoder().encode(meal.items) else { return nil }
        let nutrients = meal.items.reduce(NutrientMap()) { $0 + $1.nutrients }
        let biggest = meal.items.sorted { ($0.calories ?? 0) > ($1.calories ?? 0) }.prefix(2)
        self.init(
            id: meal.id,
            name: Tray.Names(meal.items).title,
            calories: nutrients[.calories] ?? 0,
            protein: nutrients[.protein] ?? 0,
            pictures: biggest.compactMap(picture),
            items: items
        )
    }
}

// MARK: - Food drawings

@MainActor
extension WidgetFoodArt {
    /// Three times the largest it is drawn in the widget.
    private static let pixels: CGFloat = 144

    /// Draws one for the widget, once for each build of the app. Nil when it can't be kept.
    static func file(for picture: FoodPicture) -> String? {
        let file = "\(picture.rawValue)-\(Utilities.buildNumber ?? "0").png"
        guard let folder, let url = url(file) else { return nil }
        if FileManager.default.fileExists(atPath: url.path) { return file }
        guard let drawing = UIImage(named: picture.assetName) else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let side = CGSize(width: pixels, height: pixels)
        let data = UIGraphicsImageRenderer(size: side, format: format).pngData { _ in drawing.draw(in: CGRect(origin: .zero, size: side)) }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            return file
        } catch {
            return nil
        }
    }

    /// Takes away the ones a new snapshot doesn't use.
    static func keepOnly(_ files: Set<String>) {
        guard let folder, let kept = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return }
        for file in kept where !files.contains(file) { try? FileManager.default.removeItem(at: folder.appending(path: file)) }
    }
}

// MARK: - Interactor

extension CoreInteractor {

    /// As the app goes to the background, which is when the widget can be seen.
    func refreshDaySnapshot() {
        guard let user = currentUser else { return }
        let snapshot = DaySnapshot.make(
            meals: userMeals,
            measurements: bodyMeasurements,
            plan: currentDietPlan,
            weightUnit: user.submittedWeightUnitPreference ?? .kilograms,
            quiet: DaySnapshot.Quiet(
                weighIn: weighInReminder, foodDayOff: foodDayOff, until: remindersQuietUntil, isTrainingOnly: isTrainingOnly
            ),
            previous: DaySnapshotStore.read(),
            picture: { item in
                let chosen = item.sourceType == .ingredient ? foods.first { $0.id == item.sourceId }?.chosenPicture : nil
                return (chosen ?? FoodPicture.shown(for: item.displayName)).flatMap(WidgetFoodArt.file(for:))
            }
        )
        DaySnapshotStore.write(snapshot)
        WidgetFoodArt.keepOnly(Set(snapshot.usualMeals.values.joined().flatMap(\.pictures)))
    }
}

/// The app may have been launched in the background for this, where no list hears of a save. So the snapshot
/// itself is changed, and is what says whether the meal is logged.
extension CoreInteractor: WidgetMealHandling {

    func logUsualMeal(id: String, for time: DaySnapshot.MealTime) async {
        await logUsualMeal(id: id, for: time, in: SharedWorkoutStorage.sharedDefaults)
    }

    func undoWidgetMeal(id: String) async {
        await undoWidgetMeal(id: id, in: SharedWorkoutStorage.sharedDefaults)
    }

    func logUsualMeal(id: String, for time: DaySnapshot.MealTime, in defaults: UserDefaults?) async {
        let now = Date()
        guard mayKeepData, let userId = currentUser?.userId,
              let before = DaySnapshotStore.read(from: defaults),
              let usual = before.usualMeals[time]?.first(where: { $0.id == id }),
              let items = try? JSONDecoder().decode([MealItemModel].self, from: usual.items) else { return }
        let meal = MealLogModel(authorId: userId, dayKey: now.dayKey, date: now, items: items.map { $0.asNewItem() })
        guard let after = before.logging(usual, for: time, mealId: meal.mealId, at: now) else { return }
        // Before anything is awaited, so that a second tap finds it logged.
        DaySnapshotStore.write(after, to: defaults)
        do {
            try await mealLogManager.saveMeal(meal)
            trackEvent(eventName: "WhatsNextWidget_LogMeal_Success", parameters: nil, type: .analytic)
        } catch {
            DaySnapshotStore.write(before, to: defaults)
            trackEvent(eventName: "WhatsNextWidget_LogMeal_Fail", parameters: error.eventParameters, type: .severe)
            return
        }
        await openKeptLogs()
        await mealsChanged(logged: meal)?.value
    }

    func undoWidgetMeal(id: String, in defaults: UserDefaults?) async {
        guard mayKeepData, currentUser != nil, let before = DaySnapshotStore.read(from: defaults), let after = before.undoing(mealId: id) else { return }
        DaySnapshotStore.write(after, to: defaults)
        do {
            try await mealLogManager.deleteMeal(id: id)
            trackEvent(eventName: "WhatsNextWidget_Undo_Success", parameters: nil, type: .analytic)
        } catch {
            DaySnapshotStore.write(before, to: defaults)
            trackEvent(eventName: "WhatsNextWidget_Undo_Fail", parameters: error.eventParameters, type: .severe)
            return
        }
        await openKeptLogs()
        await mealsChanged(deleted: id)?.value
    }
}
