//
//  TodayMoment.swift
//  Compound
//
//  The day as a row of moments: what was done, when, and what is still to come. A pure function of
//  what was logged and a date, ported from the React Native app's `today/moments.ts`.
//

import Foundation

/// A meal is named by its hour. Anything between the three is a snack.
enum MealName: String, CaseIterable, Sendable {
    case breakfast, lunch, dinner, snack

    // The hours are Compound's own choice, not a finding.
    init(at date: Date, calendar: Calendar = .current) {
        switch calendar.component(.hour, from: date) {
        case 4..<11: self = .breakfast
        case 11..<16: self = .lunch
        case 17..<22: self = .dinner
        default: self = .snack
        }
    }

    var title: String {
        switch self {
        case .breakfast: return String(localized: "Breakfast")
        case .lunch: return String(localized: "Lunch")
        case .dinner: return String(localized: "Dinner")
        case .snack: return String(localized: "Snack")
        }
    }
}

struct TodayMoment: Identifiable, Equatable {

    enum Kind: Equatable {
        /// What there is to set up, none of it needed to log.
        case setUp
        /// The week is ready to look back on, and its target to set.
        case checkIn
        case weighIn
        case workout
        /// A swim, a ride or a run from the training plan.
        case cardio(TodayCardio)
        case rest
        /// One already logged.
        case meal(MealLogModel)
        /// Food still to log. Without a name it is any meal; `isLast` when no other is expected after it.
        case nextMeal(MealName?, isLast: Bool)
        /// No workout to do: nothing is followed, or the program has run out.
        case program
        /// Logging is paused.
        case loggingBreak
        /// Steps have never arrived.
        case health
        /// They last all day, so they always come at the end.
        case steps
    }

    let id: String
    let kind: Kind
    var isDone = false
    /// When it was done, or was on the same day last week. Nil when that isn't known, or has gone by.
    var time: Date?
    /// How far along it is, 0 to 1.
    var fraction: Double = 0
    /// It can be done today, but the training plan has it on another day. So the day never opens on it.
    var waits = false

    var isCardio: Bool {
        if case .cardio = kind { true } else { false }
    }
}

// MARK: - Building the day

struct TodayMoments: Equatable {

    /// What the day is built from. The caller leaves out other people's and deleted documents.
    struct Input {
        /// When the user's own finished workouts began.
        var workoutTimes: [Date] = []
        var meals: [MealLogModel] = []
        var weighInTimes: [Date] = []
        var training: TodayChecklist.Training = .nothingPlanned
        /// When the workout finished today began.
        var trainedAt: Date?
        /// The training plan's sessions for today, but for its lifts.
        var cardio: [TodayCardio] = []
        /// The training plan has no lift today.
        var liftWaits = false
        var isFoodDone = false
        /// Nil until steps have ever arrived.
        var steps: (isDone: Bool, fraction: Double)?
        /// Setting up isn't finished.
        var hasSetUp = false
        var hasCheckIn = false
        var isOnBreak = false
        /// Apple Health isn't connected, and the offer hasn't been hidden.
        var offersHealth = false
        /// Only here to train: nothing about food or weight is asked for.
        var isTrainingOnly = false
    }

    // What follows is Compound's own choice, not a finding.

    /// A meal is expected until this long after its time.
    static let lateMinutes = 120
    /// From noon a missed weigh-in is no longer what the day opens on.
    static let weighInUntilHour = 12

    /// `TodayStrip` says how they fit along the top of the screen.
    let all: [TodayMoment]

    /// Where now falls: after this many.
    var behind: Int { all.filter { $0.isDone && $0.kind != .steps }.count }

    // MARK: Planned times

    /// When something was first done on the same day last week, as a time today.
    static func plannedTime(_ times: [Date], now: Date, calendar: Calendar = .current) -> Date? {
        guard let lastWeek = calendar.date(byAdding: .day, value: -7, to: now) else { return nil }
        let day = calendar.dayRange(of: lastWeek)
        let minutes = times.filter(day.contains).map { minute(of: $0, calendar) }
        guard let first = minutes.min() else { return nil }
        return calendar.date(bySettingHour: first / 60, minute: first % 60, second: 0, of: now)
    }

    /// The meals eaten on the same day last week that are still to come today.
    static func expectedMeals(_ meals: [MealLogModel], now: Date, calendar: Calendar = .current) -> [(name: MealName, time: Date)] {
        // The day's totals from Apple Health are not a meal, and carry no time of one.
        // Only these two days are asked about, so only their meals are named.
        let today = calendar.dayRange(of: now)
        let lastWeek = calendar.date(byAdding: .day, value: -7, to: now).map { calendar.dayRange(of: $0) }
        let times = meals
            .filter { (today.contains($0.date) || lastWeek?.contains($0.date) == true) && !$0.isHealthKitImport }
            .map(\.date)
        return [MealName.breakfast, .lunch, .dinner].compactMap { name in
            let own = times.filter { MealName(at: $0, calendar: calendar) == name }
            guard let time = plannedTime(own, now: now, calendar: calendar),
                  !own.contains(where: today.contains),
                  minute(of: now, calendar) <= minute(of: time, calendar) + lateMinutes else { return nil }
            return (name, time)
        }
    }

    private static func minute(of date: Date, _ calendar: Calendar) -> Int {
        calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
    }

    // MARK: Build

    /// What was done, in order, then what is to come by its planned time, then steps.
    static func build(_ input: Input, now: Date, calendar: Calendar = .current) -> TodayMoments {
        var planned: [String: Date] = [:]
        var others: [TodayMoment] = []
        /// Its planned time, while that is still ahead.
        let ahead = { (time: Date?) -> Date? in time.flatMap { $0 > now ? $0 : nil } }

        if input.hasSetUp { others.append(TodayMoment(id: "setUp", kind: .setUp)) }
        if input.hasCheckIn { others.append(TodayMoment(id: "checkIn", kind: .checkIn)) }

        let weighedAt = input.weighInTimes.filter(calendar.dayRange(of: now).contains).max()
        if weighedAt != nil || !input.isTrainingOnly {
            others.append(TodayMoment(
                id: "weighIn",
                kind: .weighIn,
                isDone: weighedAt != nil,
                time: weighedAt ?? ahead(plannedTime(input.weighInTimes, now: now, calendar: calendar))
            ))
        }

        if case .planned = input.training { planned["workout"] = plannedTime(input.workoutTimes, now: now, calendar: calendar) }
        others += input.cardio.map { TodayMoment(id: $0.id, kind: .cardio($0), isDone: $0.isDone) }
        others.append(trainingMoment(input, time: ahead(planned["workout"])))

        for food in foodMoments(input, now: now, calendar: calendar) {
            planned[food.id] = food.time
            others.append(TodayMoment(id: food.id, kind: food.kind, time: ahead(food.time)))
        }

        if let steps = input.steps {
            others.append(TodayMoment(id: "steps", kind: .steps, isDone: steps.isDone, fraction: steps.fraction))
        } else if input.offersHealth {
            others.append(TodayMoment(id: "health", kind: .health))
        }

        let today = now.dayKey
        let eaten = input.meals.filter { $0.dayKey == today }.sorted { $0.date < $1.date }
        let meals = eaten.map { TodayMoment(id: $0.mealId, kind: .meal($0), isDone: true, time: $0.date) }
        return TodayMoments(all: ordered(others + meals, planned: planned, now: now, calendar: calendar))
    }

    /// Food still to log, each at its planned time.
    private static func foodMoments(_ input: Input, now: Date, calendar: Calendar) -> [TodayMoment] {
        if input.isTrainingOnly { return [] }
        if input.isOnBreak { return [TodayMoment(id: "break", kind: .loggingBreak)] }
        if input.isFoodDone { return [] }
        let expected = expectedMeals(input.meals, now: now, calendar: calendar)
        guard !expected.isEmpty else { return [TodayMoment(id: "nextMeal", kind: .nextMeal(nil, isLast: true))] }
        return expected.enumerated().map { index, meal in
            TodayMoment(id: "next-\(meal.name.rawValue)", kind: .nextMeal(meal.name, isLast: index == expected.count - 1), time: meal.time)
        }
    }

    /// `time` is the planned one, while that is still ahead.
    private static func trainingMoment(_ input: Input, time: Date?) -> TodayMoment {
        switch input.training {
        case .done: return TodayMoment(id: "workout", kind: .workout, isDone: true, time: input.trainedAt)
        case .restDay: return TodayMoment(id: "rest", kind: .rest, isDone: true)
        case .planned: return TodayMoment(id: "workout", kind: .workout, time: input.liftWaits ? nil : time, waits: input.liftWaits)
        case .nothingPlanned: return TodayMoment(id: "program", kind: .program)
        }
    }

    private static func ordered(_ moments: [TodayMoment], planned: [String: Date], now: Date, calendar: Calendar) -> [TodayMoment] {
        /// A workout with no time goes past the morning's things, then before all that is left.
        let midday = max(now, calendar.date(bySettingHour: weighInUntilHour, minute: 0, second: 0, of: now) ?? now)
        /// What has no time comes after what has, in this order.
        let place = { (moment: TodayMoment) -> (Date, Int) in
            if moment.waits { return (.distantFuture, 3) }
            switch moment.kind {
            case .setUp: return (.distantPast, 0)
            case .checkIn: return (.distantPast, 1)
            case .workout: return (moment.time ?? planned[moment.id] ?? midday, 0)
            case .cardio: return (midday, 0)
            case .nextMeal: return (moment.time ?? planned[moment.id] ?? .distantFuture, 1)
            case .weighIn: return (moment.time ?? .distantFuture, 2)
            case .program: return (.distantFuture, 0)
            case .loggingBreak: return (.distantFuture, 3)
            default: return (.distantFuture, 4)
            }
        }
        let steps = moments.filter { $0.kind == .steps }
        let rest = moments.filter { $0.kind != .steps }
        // A stable sort: things logged in the same minute keep the order they came in.
        let done = rest.filter(\.isDone).enumerated()
            .sorted { ($0.element.time ?? .distantPast, $0.offset) < ($1.element.time ?? .distantPast, $1.offset) }
            .map(\.element)
        let toCome = rest.filter { !$0.isDone }.sorted { place($0) < place($1) }
        return done + toCome + steps
    }

    // MARK: What the screen opens on

    /// What is next, or what the day came to. `isBack` is after a long gap.
    func opening(
        isUnderWay: Bool,
        isComplete: Bool,
        isNew: Bool,
        isBack: Bool = false,
        opensSetUp: Bool = false,
        now: Date,
        calendar: Calendar = .current
    ) -> TodayMoment? {
        let find = { (kinds: [TodayMoment.Kind]) in all.first { kinds.contains($0.kind) } }
        if isUnderWay { return find([.workout]) ?? find([.program]) ?? all.first }
        // After a long gap, hello comes before anything there is to settle.
        if isBack, let workout = find([.workout]), !workout.isDone { return workout }
        if opensSetUp, let setUp = find([.setUp]) { return setUp }
        if let checkIn = find([.checkIn]) { return checkIn }
        // What the checklist counts can all be done with a ride still to go.
        if isComplete { return all.first { $0.isCardio && !$0.isDone } ?? find([.workout, .rest]) ?? (behind > 0 ? all[behind - 1] : all.first) }

        let isMorning = calendar.component(.hour, from: now) < Self.weighInUntilHour
        let next = all.first { moment in
            guard !moment.isDone, !moment.waits else { return false }
            switch moment.kind {
            case .workout, .cardio, .nextMeal: return true
            case .weighIn: return isMorning
            case .program: return isNew
            default: return false
            }
        }
        return next
            ?? all.first { !$0.isDone && !$0.waits && $0.kind != .program && $0.kind != .health && $0.kind != .setUp }
            ?? all.last { $0.isCardio }
            ?? all.first
    }
}
