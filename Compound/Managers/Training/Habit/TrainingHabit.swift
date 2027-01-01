//
//  TrainingHabit.swift
//  Compound
//

import Foundation

/// The days someone picked to train on, the moment they picked ("After work") and who they say they are
/// becoming. The day says when; the plan says what, so a day that gets away leaves its workout next.
/// Kept in the private settings. Nothing about food or body weight ever goes on it.
struct TrainingHabit: Equatable {
    /// Monday 1 to Sunday 7, in order, and never empty.
    var days: [Int]
    /// "After work", in the person's words.
    var cue: String
    /// The moment itself, after midnight.
    var minutes: Int
    /// "who trains 3 times a week". Nil when they left it out.
    var identity: String?
    var reminds: Bool

    static let daysInWeek = 1...7
    /// The length of a short workout (`WorkoutSessionModel.keepShortSets`). Compound's own choice.
    static let shortMinutes = 10
    /// Long enough for a sentence, and short enough for a notification's title.
    static let mostCueCharacters = 40
    static let mostIdentityCharacters = 60

    init(days: [Int], cue: String, minutes: Int, identity: String? = nil, reminds: Bool = false) {
        self.days = Self.inOrder(days)
        self.cue = cue
        self.minutes = minutes
        self.identity = identity
        self.reminds = reminds
    }

    /// Nil before days were picked, and after they were given up.
    init?(_ settings: PrivateUserSettings) {
        let days = Self.inOrder(settings.trainingDays ?? [])
        guard !days.isEmpty else { return nil }
        let cue = settings.trainingCue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let minutes = settings.trainingCueMinutes ?? Cue.afterWork.minutes
        self.init(
            days: days,
            cue: cue.isEmpty ? Cue.afterWork.words : cue,
            minutes: min(max(minutes, 0), 24 * 60 - 1),
            identity: settings.trainingIdentity.flatMap { $0.isEmpty ? nil : $0 },
            reminds: settings.pushTrainingReminders ?? false
        )
    }

    private static func inOrder(_ days: [Int]) -> [Int] { Set(days).intersection(daysInWeek).sorted() }

    /// The moments offered. Each already happens, which is what makes it a cue; the times are Compound's own guess.
    enum Cue: CaseIterable {
        case wakeUp, lunch, afterWork, schoolRun

        var words: String {
            switch self {
            case .wakeUp: String(localized: "When I get up")
            case .lunch: String(localized: "At lunch")
            case .afterWork: String(localized: "After work")
            case .schoolRun: String(localized: "After the school run")
            }
        }

        var minutes: Int {
            switch self {
            case .wakeUp: 6 * 60 + 30
            case .lunch: 12 * 60 + 30
            case .afterWork: 17 * 60 + 30
            case .schoolRun: 9 * 60 + 15
            }
        }

        var symbol: String {
            switch self {
            case .wakeUp: Symbol.morning
            case .lunch: Symbol.meal
            case .afterWork: Symbol.work
            case .schoolRun: Symbol.school
            }
        }
    }

    /// "who trains 3 times a week"
    static func trainsWeekly(_ times: Int) -> String { String(localized: "who trains \(times) times a week") }

    /// Whether the words are only the number of days said again, so that they follow it when it changes.
    var identityIsItsDays: Bool { identity == Self.trainsWeekly(days.count) }

    /// With other days, and the words that count them kept true.
    func on(_ days: [Int]) -> TrainingHabit {
        var copy = TrainingHabit(days: days, cue: cue, minutes: minutes, identity: identity, reminds: reminds)
        if identityIsItsDays { copy.identity = Self.trainsWeekly(copy.days.count) }
        return copy
    }

    // MARK: - Words

    /// "after work", inside a sentence.
    var cueInside: String { cue.prefix(1).lowercased() + cue.dropFirst() }

    /// "Mon, Wed, and Fri", or "every day".
    func dayNames(calendar: Calendar = .current) -> String {
        guard days.count < Self.daysInWeek.count else { return String(localized: "every day") }
        // Calendar's symbols start on Sunday.
        return days.map { calendar.shortWeekdaySymbols[$0 % 7] }.formatted(.list(type: .and))
    }

    /// "5:30 PM"
    func timeText(calendar: Calendar = .current) -> String { Self.timeText(minutes, calendar: calendar) }

    static func timeText(_ minutes: Int, calendar: Calendar = .current) -> String {
        date(minutes, on: calendar.startOfDay(for: Date()), calendar: calendar).formatted(date: .omitted, time: .shortened)
    }

    static func date(_ minutes: Int, on day: Date, calendar: Calendar) -> Date {
        calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day) ?? day
    }
}

extension PrivateUserSettings {
    var trainingHabit: TrainingHabit? { TrainingHabit(self) }

    /// Saves merge, so giving the days up writes an empty list rather than nothing.
    mutating func setTrainingHabit(_ habit: TrainingHabit?) {
        trainingDays = habit?.days ?? []
        pushTrainingReminders = habit?.reminds ?? false
        guard let habit else { return }
        trainingCue = habit.cue
        trainingCueMinutes = habit.minutes
        trainingIdentity = habit.identity ?? ""
    }
}
