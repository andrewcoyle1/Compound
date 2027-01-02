//
//  DaySnapshot.swift
//  Compound
//
//  What the What's Next widget shows through a day: the weigh-in, each meal and what is left. The app writes it
//  to the App Group, and the widget works out which one is next (`face(at:tiles:)`). Compiled into both targets,
//  so it only uses Foundation and WidgetKit, and holds no words.
//

import Foundation
import WidgetKit

struct DaySnapshot: Codable, Equatable {

    enum MealTime: String, Codable, CaseIterable {
        case breakfast, lunch, dinner

        /// The hours it is asked about in, as `MealName` has them. Compound's own choice.
        var hours: Range<Int> {
            switch self {
            case .breakfast: 4..<11
            case .lunch: 11..<16
            case .dinner: 17..<22
            }
        }
    }

    struct Target: Codable, Equatable {
        var calories: Double
        var protein: Double
    }

    struct UsualMeal: Codable, Equatable, Identifiable {
        var id: String
        var name: String
        var calories: Double
        var protein: Double
        /// Files in `WidgetFoodArt`'s folder.
        var pictures: [String]
        /// Its foods as the app stores them, so that what is logged is what the button said.
        var items: Data
    }

    /// A meal logged from the widget, for Undo.
    struct WidgetLog: Codable, Equatable {
        var mealId: String
        var time: MealTime
        var name: String
        var calories: Double
        var protein: Double
        var date: Date
    }

    /// Start of the day the figures are for. On a later day nothing has been eaten yet.
    var day: Date
    var eatenCalories = 0.0
    var eatenProtein = 0.0
    var loggedMeals: [MealTime] = []
    /// Anything at all, a snack included.
    var hasEaten = false
    /// For `day` and the six after it. Empty without a plan.
    var targets: [Target?] = []
    var usualMeals: [MealTime: [UsualMeal]] = [:]
    /// The meals logged on most of the last days, which a day isn't done without.
    var habitualMeals: [MealTime] = []

    /// The start of each day weighed, back to the start of the week at least.
    var weighInDays: [Date] = []
    var hasEverWeighedIn = true
    var enoughWeighIns = 5
    var stopsAtEnough = true
    var skipsWeekends = false
    /// Today's, as the app writes it. Never on the Lock Screen.
    var weight: String?

    /// The day of the week that isn't for logging food, 1 for Sunday.
    var dayOff: Int?
    var quietUntil: Date?
    var isTrainingOnly = false
    var lastLog: WidgetLog?

    static func empty(day: Date) -> DaySnapshot { DaySnapshot(day: day) }
}

// MARK: - What is next

extension DaySnapshot {

    /// What can be switched off in Edit Widget.
    enum Tile: CaseIterable {
        case weighIn, breakfast, lunch, dinner, left

        init(_ time: MealTime) {
            switch time {
            case .breakfast: self = .breakfast
            case .lunch: self = .lunch
            case .dinner: self = .dinner
            }
        }
    }

    enum Face: Equatable {
        case setUp
        case trainingOnly
        /// Nil until the break is ended by hand.
        case onBreak(until: Date?)
        case dayOff
        case weighIn
        case meal(MealTime)
        case justLogged(WidgetLog)
        case left
        case done
        /// Nothing to log now. The meal is the next one today, if there is one.
        case quiet(next: MealTime?)
    }

    /// How long Undo stays, and the hours a weigh-in is asked for in. Compound's own choices.
    static let undoTime: TimeInterval = 5 * 60
    static let weighInHours = 4..<10

    /// As it stands at a time: a day after the one it was written for starts empty.
    func on(_ date: Date, calendar: Calendar = .current) -> DaySnapshot {
        guard !calendar.isDate(date, inSameDayAs: day), date > day else { return self }
        var later = self
        later.day = calendar.startOfDay(for: date)
        later.eatenCalories = 0
        later.eatenProtein = 0
        later.loggedMeals = []
        later.hasEaten = false
        later.weight = nil
        later.lastLog = nil
        let days = calendar.dateComponents([.day], from: day, to: later.day).day ?? 0
        later.targets = Array(targets.dropFirst(days))
        return later
    }

    var target: Target? { targets.first ?? nil }

    /// Days weighed in the calendar week of a date.
    func weighIns(inWeekOf date: Date, calendar: Calendar = .current) -> Int {
        weighInDays.count { calendar.isDate($0, equalTo: date, toGranularity: .weekOfYear) }
    }

    func face(at date: Date, tiles: Set<Tile>, calendar: Calendar = .current) -> Face {
        let today = on(date, calendar: calendar)
        let hour = calendar.component(.hour, from: date)
        if isTrainingOnly { return .trainingOnly }
        if let lastLog = today.lastLog, date < lastLog.date.addingTimeInterval(Self.undoTime) { return .justLogged(lastLog) }
        if let quietUntil, quietUntil > date { return .onBreak(until: quietUntil == .distantFuture ? nil : quietUntil) }
        if tiles.contains(.weighIn), today.isWeighInDue(at: date, hour: hour, calendar: calendar) { return .weighIn }
        if calendar.component(.weekday, from: date) == dayOff { return .dayOff }
        if let meal = MealTime.allCases.first(where: { $0.hours.contains(hour) }),
           tiles.contains(Tile(meal)), !today.loggedMeals.contains(meal) { return .meal(meal) }
        if today.loggedMeals.contains(.dinner), today.habitualMeals.allSatisfy(today.loggedMeals.contains) { return .done }
        // After midnight the day has hardly begun, and its whole target is no news.
        if tiles.contains(.left), today.hasEaten || hour >= Self.weighInHours.lowerBound { return .left }
        let next = MealTime.allCases.first {
            $0.hours.lowerBound > hour && tiles.contains(Tile($0)) && !today.loggedMeals.contains($0)
        }
        return .quiet(next: next)
    }

    private func isWeighInDue(at date: Date, hour: Int, calendar: Calendar) -> Bool {
        guard Self.weighInHours.contains(hour), !hasEaten,
              !weighInDays.contains(where: { calendar.isDate($0, inSameDayAs: date) }),
              !(skipsWeekends && calendar.isDateInWeekend(date)) else { return false }
        return !stopsAtEnough || weighIns(inWeekOf: date, calendar: calendar) < enoughWeighIns
    }
}

// MARK: - What the widget and Siri change without the rest of the app

extension DaySnapshot {

    /// Nil when that meal is logged already, as on a second tap.
    func logging(_ meal: UsualMeal, for time: MealTime, mealId: String, at date: Date, calendar: Calendar = .current) -> DaySnapshot? {
        var today = on(date, calendar: calendar)
        guard !today.loggedMeals.contains(time) else { return nil }
        today.loggedMeals.append(time)
        today.hasEaten = true
        today.eatenCalories += meal.calories
        today.eatenProtein += meal.protein
        today.lastLog = WidgetLog(mealId: mealId, time: time, name: meal.name, calories: meal.calories, protein: meal.protein, date: date)
        return today
    }

    /// Nil when the meal isn't the one just logged.
    func undoing(mealId: String) -> DaySnapshot? {
        guard let lastLog, lastLog.mealId == mealId else { return nil }
        var before = self
        before.loggedMeals.removeAll { $0 == lastLog.time }
        before.eatenCalories = max(0, eatenCalories - lastLog.calories)
        before.eatenProtein = max(0, eatenProtein - lastLog.protein)
        before.hasEaten = before.eatenCalories > 0 || !before.loggedMeals.isEmpty
        before.lastLog = nil
        return before
    }

    func weighing(_ weight: String, at date: Date, now: Date, calendar: Calendar = .current) -> DaySnapshot {
        var today = on(now, calendar: calendar)
        let weighed = calendar.startOfDay(for: date)
        if !today.weighInDays.contains(weighed) { today.weighInDays.append(weighed) }
        today.hasEverWeighedIn = true
        if calendar.isDate(date, inSameDayAs: now) { today.weight = weight }
        return today
    }
}

// MARK: - The App Group

enum DaySnapshotStore {

    /// Apart from `WidgetSnapshot`, which is also written where the meals aren't known.
    static let key = "widget.day.v1"
    static let widgetKind = "WhatsNextWidget"

    static let logWeightURL = URL(string: "compound://log/weight")!
    static let logMealURL = URL(string: "compound://log/meal")!
    static let photoMealURL = URL(string: "compound://log/meal/photo")!
    static let scanMealURL = URL(string: "compound://log/meal/barcode")!
    static let searchMealURL = URL(string: "compound://log/meal/search")!
    static let nutritionURL = URL(string: "compound://tab/nutrition")!
    static let todayURL = URL(string: "compound://tab/today")!

    static func read(from defaults: UserDefaults? = SharedWorkoutStorage.sharedDefaults) -> DaySnapshot? {
        defaults?.data(forKey: key).flatMap { try? JSONDecoder().decode(DaySnapshot.self, from: $0) }
    }

    static func write(_ snapshot: DaySnapshot, to defaults: UserDefaults? = SharedWorkoutStorage.sharedDefaults) {
        guard let defaults, read(from: defaults) != snapshot, let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: key)
        WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
    }

    /// With the account, so that nothing of it stays on the Home Screen.
    static func clear(from defaults: UserDefaults? = SharedWorkoutStorage.sharedDefaults) {
        guard let defaults, defaults.data(forKey: key) != nil else { return }
        defaults.removeObject(forKey: key)
        WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
    }
}

/// The few food drawings the widget needs, kept in the App Group: the whole set is only in the app.
enum WidgetFoodArt {
    static var folder: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedWorkoutStorage.appGroupIdentifier)?
            .appending(path: "FoodArt", directoryHint: .isDirectory)
    }

    static func url(_ file: String) -> URL? { folder?.appending(path: file) }
}

// MARK: - Timeline

enum DayTimeline {

    /// Now, and each time the face can change by itself until the end of tomorrow.
    static func dates(snapshot: DaySnapshot?, now: Date, calendar: Calendar = .current) -> [Date] {
        guard let snapshot else { return [now] }
        let today = calendar.startOfDay(for: now)
        let hours = Set([0, DaySnapshot.weighInHours.lowerBound, DaySnapshot.weighInHours.upperBound]
            + DaySnapshot.MealTime.allCases.flatMap { [$0.hours.lowerBound, $0.hours.upperBound] })
        var dates = [0, 1].compactMap { calendar.date(byAdding: .day, value: $0, to: today) }.flatMap { day in
            hours.compactMap { calendar.date(bySettingHour: $0, minute: 0, second: 0, of: day) }
        }
        if let log = snapshot.lastLog { dates.append(log.date.addingTimeInterval(DaySnapshot.undoTime)) }
        if let quietUntil = snapshot.quietUntil, let last = dates.max(), quietUntil < last { dates.append(quietUntil) }
        return [now] + Set(dates).filter { $0 > now }.sorted()
    }
}
