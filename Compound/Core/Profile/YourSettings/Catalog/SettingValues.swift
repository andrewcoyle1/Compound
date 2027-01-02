//
//  SettingValues.swift
//  Compound
//
//  What each setting is now, what we set it to, and writing one. Values live in five documents and on the phone; this is the
//  only place that knows which field is which. Reading and writing are pure, so they are tested without a
//  screen.
//

import Foundation

struct RestTimes: Equatable {
    var heavy: Int
    var big: Int
    var small: Int
}

enum SettingValue: Equatable {
    case flag(Bool)
    case option(String)
    case hour(Int)
    case rest(RestTimes)
}

struct SettingUnits: Equatable {
    var weight: WeightUnitPreference
    var height: LengthUnitPreference
    var distance: DistanceUnitPreference

    /// By the phone's region, until picked.
    static func ours(_ locale: Locale) -> SettingUnits {
        let isMetric = locale.measurementSystem == .metric
        return SettingUnits(
            weight: isMetric ? .kilograms : .pounds,
            height: isMetric ? .centimeters : .inches,
            distance: isMetric ? .kilometers : .miles
        )
    }

    /// Distance came after height, so it follows height until it has its own.
    init(user: UserModel?, locale: Locale) {
        let ours = Self.ours(locale)
        weight = user?.submittedWeightUnitPreference ?? ours.weight
        height = user?.submittedLengthUnitPreference ?? ours.height
        distance = user?.submittedDistanceUnitPreference
            ?? (user?.submittedLengthUnitPreference).map { $0 == .centimeters ? .kilometers : .miles }
            ?? ours.distance
    }

    init(weight: WeightUnitPreference, height: LengthUnitPreference, distance: DistanceUnitPreference) {
        self.weight = weight
        self.height = height
        self.distance = distance
    }
}

struct SettingValues {
    var units: SettingUnits
    var workout: WorkoutSettings
    var food: FoodLogSettings
    var week: NutritionStrategySettings
    var alerts: PrivateUserSettings
    /// Kept on this phone, in no document.
    var feedback: FeedbackSwitches

    /// Everything as we set it.
    static func ours(locale: Locale) -> SettingValues {
        SettingValues(
            units: .ours(locale),
            workout: WorkoutSettings(authorId: ""),
            food: FoodLogSettings(authorId: ""),
            week: NutritionStrategySettings(authorId: ""),
            alerts: PrivateUserSettings(),
            feedback: FeedbackSwitches()
        )
    }

    subscript(key: SettingKey) -> SettingValue {
        get { value(key) }
        set { set(newValue, for: key) }
    }

    // MARK: - Reading

    private func value(_ key: SettingKey) -> SettingValue {
        switch key.group {
        case .you, .yours: unitValue(key)
        case .train: workoutValue(key)
        case .eat: foodValue(key)
        case .people: .flag(key.alert.map { alerts.isSocialPushEnabled(for: $0) } ?? true)
        case .app: alertValue(key)
        }
    }

    private func unitValue(_ key: SettingKey) -> SettingValue {
        switch key {
        case .height: .option(units.height.rawValue)
        case .distance: .option(units.distance.rawValue)
        default: .option(units.weight.rawValue)
        }
    }

    private func workoutValue(_ key: SettingKey) -> SettingValue {
        switch key {
        case .restSound: .flag(workout.restTimerPlaySound)
        case .restTap: .flag(workout.restTimerVibrate)
        case .lockScreen: .flag(workout.showsOnLockScreen)
        case .screenOn: .flag(workout.keepAlive)
        case .changeAsIGo: .flag(workout.smartProgressionApplyInSession)
        case .goesUpFirst: .option(workout.smartProgressionAdjustmentMode.rawValue)
        case .setStartsWith: .option(workout.smartProgressionInitialLogFill.rawValue)
        default: .rest(workout.restTimes)
        }
    }

    private func foodValue(_ key: SettingKey) -> SettingValue {
        switch key {
        case .brandedFoods: .flag(food.showBrandedFoods)
        case .openFoodFacts: .flag(food.showOpenFoodFactsFoods)
        case .straightToTarget: .flag(week.fastCheckIn)
        case .missedDays: .flag(week.partialLoggingEnabled)
        case .foodBreak: .flag(week.loggingBreakEnabled)
        case .fasting: .flag(week.fastingEnabled)
        case .weighIn: .flag(week.weighInEnabled)
        default: .option(String(week.checkInWeekday))
        }
    }

    private func alertValue(_ key: SettingKey) -> SettingValue {
        switch key {
        case .sounds: .flag(feedback.sounds)
        case .vibration: .flag(feedback.vibration)
        case .streak: .flag(alerts.isStreakReminderEnabled)
        case .weeklyDigest: .flag(alerts.isWeeklyDigestEnabled)
        case .meals: .flag(alerts.isMealRemindersEnabled)
        case .coachOn: .flag(alerts.coachEnabled ?? true)
        case .coachReads: .flag(alerts.coachConsent ?? false)
        default: .hour(alerts.reminderHour ?? PrivateUserSettings.defaultReminderHour)
        }
    }

    // MARK: - Writing

    private mutating func set(_ value: SettingValue, for key: SettingKey) {
        switch value {
        case .flag(let isOn): setFlag(isOn, for: key)
        case .option(let raw): setOption(raw, for: key)
        case .hour(let hour): alerts.reminderHour = hour
        case .rest(let times): workout.restTimes = times
        }
    }

    private mutating func setFlag(_ isOn: Bool, for key: SettingKey) {
        if let alert = key.alert {
            alerts = alerts.settingSocialPush(alert, isEnabled: isOn)
            return
        }
        guard !setWorkoutFlag(isOn, for: key), !setFoodFlag(isOn, for: key) else { return }
        switch key {
        case .sounds: feedback.sounds = isOn
        case .vibration: feedback.vibration = isOn
        case .streak: alerts.socialPushStreakReminder = isOn
        case .weeklyDigest: alerts.socialPushWeeklyDigest = isOn
        case .meals: alerts.pushMealReminders = isOn
        case .coachOn: alerts.coachEnabled = isOn
        case .coachReads: alerts.coachConsent = isOn
        default: break
        }
    }

    private mutating func setWorkoutFlag(_ isOn: Bool, for key: SettingKey) -> Bool {
        switch key {
        case .restSound: workout.restTimerPlaySound = isOn
        case .restTap: workout.restTimerVibrate = isOn
        case .lockScreen: workout.showOnLockScreen = isOn
        case .screenOn: workout.keepAlive = isOn
        case .changeAsIGo: workout.smartProgressionApplyInSession = isOn
        default: return false
        }
        return true
    }

    private mutating func setFoodFlag(_ isOn: Bool, for key: SettingKey) -> Bool {
        switch key {
        case .brandedFoods: food.showBrandedFoods = isOn
        case .openFoodFacts: food.showOpenFoodFactsFoods = isOn
        case .straightToTarget: week.fastCheckIn = isOn
        case .missedDays: week.partialLoggingEnabled = isOn
        case .foodBreak: week.loggingBreakEnabled = isOn
        case .fasting: week.fastingEnabled = isOn
        case .weighIn: week.weighInEnabled = isOn
        default: return false
        }
        return true
    }

    private mutating func setOption(_ raw: String, for key: SettingKey) {
        switch key {
        case .weight: units.weight = WeightUnitPreference(rawValue: raw) ?? units.weight
        case .height: units.height = LengthUnitPreference(rawValue: raw) ?? units.height
        case .distance: units.distance = DistanceUnitPreference(rawValue: raw) ?? units.distance
        case .goesUpFirst:
            workout.smartProgressionAdjustmentMode = ProgressionAdjustmentMode(rawValue: raw) ?? workout.smartProgressionAdjustmentMode
        case .setStartsWith:
            workout.smartProgressionInitialLogFill = InitialLogFillOption(rawValue: raw) ?? workout.smartProgressionInitialLogFill
        case .weekDay: week.checkInWeekday = Int(raw) ?? week.checkInWeekday
        default: break
        }
    }
}

extension SettingKey {
    /// What a friend did, for the seven that come from friends.
    var alert: ActivityNotificationModel.ActivityType? {
        switch self {
        case .likes: .like
        case .comments: .comment
        case .mentions: .mention
        case .followers: .follow
        case .nudges: .nudge
        case .shares: .share
        case .challenges: .challengeComplete
        default: nil
        }
    }
}

// MARK: - Rest

extension WorkoutSettings {

    /// Three times for the five kinds of lift the app knows. A set of six reps or fewer on a big lift has
    /// its own. Core work keeps its own shorter rest.
    var restTimes: RestTimes {
        get {
            let big = restDurationsByExerciseType[ExerciseType.compoundLower.rawValue]
                ?? restDurationsByExerciseType[ExerciseType.compoundUpper.rawValue]
            return RestTimes(
                heavy: restDurationsByExerciseType[RestDurationRules.heavyKey]
                    ?? big ?? RestDurationRules.defaultSeconds(for: .compoundLower, reps: 1),
                big: big ?? RestDurationRules.defaultSeconds(for: .compoundLower, reps: nil),
                small: restDurationsByExerciseType[ExerciseType.isolationUpper.rawValue]
                    ?? restDurationsByExerciseType[ExerciseType.isolationLower.rawValue]
                    ?? RestDurationRules.defaultSeconds(for: .isolationUpper, reps: nil)
            )
        }
        set {
            // Ours is kept as no time at all, so that it still follows the app if ours changes.
            guard newValue != .ours else {
                for key in Self.restKeys { restDurationsByExerciseType[key] = nil }
                return
            }
            let old = restTimes
            // Only what was changed is written. The heavy time is written with the big one, which it would
            // otherwise follow.
            if newValue.heavy != old.heavy || newValue.big != old.big {
                restDurationsByExerciseType[RestDurationRules.heavyKey] = newValue.heavy
            }
            if newValue.big != old.big {
                restDurationsByExerciseType[ExerciseType.compoundUpper.rawValue] = newValue.big
                restDurationsByExerciseType[ExerciseType.compoundLower.rawValue] = newValue.big
            }
            if newValue.small != old.small {
                restDurationsByExerciseType[ExerciseType.isolationUpper.rawValue] = newValue.small
                restDurationsByExerciseType[ExerciseType.isolationLower.rawValue] = newValue.small
            }
        }
    }

    private static var restKeys: [String] {
        [RestDurationRules.heavyKey] + [ExerciseType.compoundUpper, .compoundLower, .isolationUpper, .isolationLower].map(\.rawValue)
    }
}

extension RestTimes {
    static var ours: RestTimes { WorkoutSettings(authorId: "").restTimes }
}
