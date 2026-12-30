//
//  TrainingPresenter+Free.swift
//  Compound
//
//  The Training tab without a plan: the workouts done lately, the one left longest first.
//

import Foundation

/// A workout done lately, and how it went.
struct RecentWorkout: Identifiable, Equatable {
    let template: WorkoutTemplateModel
    let daysAgo: Int
    /// "6.4 t"
    let lifted: String?

    var id: String { template.id }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id && lhs.daysAgo == rhs.daysAgo && lhs.lifted == rhs.lifted
    }
}

extension TrainingPresenter {

    /// How far back a workout still counts as one of the user's own rotation, and how many show.
    /// Both are Compound's choices, about what fits the screen.
    private static let lately = 28
    private static let most = 7

    func recentWorkouts(now: Date = Date()) -> [RecentWorkout] {
        let templates = Dictionary(interactor.allWorkoutTemplates.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let isPounds = currentUser?.submittedWeightUnitPreference == .pounds
        var seen: Set<String> = []
        let latest = workoutSessions
            .filter(\.isFinishedWorkout)
            .sorted { $0.dateCreated > $1.dateCreated }
            .compactMap { session -> RecentWorkout? in
                guard let id = session.workoutTemplateId, let template = templates[id], seen.insert(id).inserted else { return nil }
                let days = calendar.dateComponents(
                    [.day], from: calendar.startOfDay(for: session.dateCreated), to: calendar.startOfDay(for: now)
                ).day ?? 0
                guard days <= Self.lately else { return nil }
                return RecentWorkout(template: template, daysAgo: max(0, days), lifted: LiftedWeight.short(session.loggedVolumeKg, isPounds: isPounds))
            }
            .prefix(Self.most)
        // The one left longest is the one whose turn it is.
        return latest.reversed()
    }

    func picked(in recent: [RecentWorkout]) -> RecentWorkout? {
        recent.first { $0.id == pickedWorkoutId } ?? recent.first
    }

    var hasTrained: Bool { workoutSessions.contains(where: \.isFinishedWorkout) }

    /// The last seven days, today last, full where there was a workout.
    func lastSevenDays(now: Date = Date()) -> [DayRing] {
        let today = calendar.startOfDay(for: now)
        let counts = Dictionary(grouping: workoutSessions.filter(\.isFinishedWorkout)) { calendar.startOfDay(for: $0.dateCreated) }.mapValues(\.count)
        return (0..<7).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }.map { day in
            let count = counts[day, default: 0]
            return DayRing(
                id: day,
                letter: day.formatted(.dateTime.weekday(.narrow)),
                spoken: day.formatted(.dateTime.weekday(.wide).month(.wide).day()),
                value: count == 0 ? String(localized: "No workout") : String(localized: "\(count) workouts"),
                fraction: count == 0 ? 0 : 1
            )
        }
    }

    /// "Your turn for quads", or when it was done if it isn't the one left longest.
    func label(of workout: RecentWorkout, in recent: [RecentWorkout]) -> String {
        guard workout.id == recent.first?.id, let muscle = WorkoutMuscle.top(of: workout.template, limit: 1).first else {
            return Self.ago(workout.daysAgo)
        }
        return String(localized: "Your turn for \(muscle.id.name.lowercased())")
    }

    static func ago(_ days: Int) -> String {
        switch days {
        case 0: return String(localized: "Today")
        case 1: return String(localized: "Yesterday")
        default: return String(localized: "\(days) days ago")
        }
    }

    func minutes(of workout: RecentWorkout) -> String {
        TodaysWorkoutCardPresenter.aboutText(TodaysWorkoutCardPresenter.estimatedDuration(of: workout.template, history: workoutSessions))
    }

    func onWorkoutPicked(_ workout: RecentWorkout) {
        pickedWorkoutId = workout.id
    }
}
