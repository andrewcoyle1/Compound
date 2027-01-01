//
//  HealthActivity.swift
//  Compound
//
//  A run, a ride, a swim or a lift that another app or a watch saved in Apple Health. It is read from Health each
//  time and never stored or uploaded, so only the person holding this phone sees it. Counting one toward a training plan
//  (`PlanMatches`) saves a `CardioSession`, on a tap.
//

import Foundation

struct HealthActivity: Identifiable, Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case run, ride, swim, lift
    }

    let id: UUID
    let kind: Kind
    let start: Date
    let end: Date
    /// Without the pauses.
    let duration: TimeInterval
    var distanceMeters: Double?
    var climbedMeters: Double?
    /// The average, in beats a minute.
    var heartRate: Double?
    /// Which app or watch saved it.
    var source: String = ""

    /// How much of it is known, to pick which of two copies to show.
    fileprivate var detailCount: Int { [distanceMeters, climbedMeters, heartRate].compactMap { $0 }.count }
}

/// What Health holds, put in order: a run that two apps saved is one line, and a lift that is logged here
/// already says so.
struct HealthActivityLog: Equatable {
    struct Entry: Identifiable, Equatable {
        let activity: HealthActivity
        /// The same one, saved by another app too.
        var copies: [HealthActivity] = []
        /// The workout logged here at the same time.
        var loggedAs: String?

        var id: UUID { activity.id }
    }

    let entries: [Entry]

    /// - Parameter apart: activities the person said were not copies of another.
    init(activities: [HealthActivity], workouts: [WorkoutSessionModel], apart: Set<UUID> = []) {
        let logged = workouts.filter(\.isFinishedWorkout)
        var entries: [Entry] = []
        // The one that knows the most is shown, whichever app saved it first.
        for activity in activities.sorted(by: { $0.detailCount > $1.detailCount }) {
            if !apart.contains(activity.id),
               let index = entries.firstIndex(where: { Self.isCopy(activity, of: $0.activity) }) {
                entries[index].copies.append(activity)
            } else {
                entries.append(Entry(activity: activity, loggedAs: Self.workout(like: activity, in: logged)?.name))
            }
        }
        self.entries = entries.sorted { $0.activity.start > $1.activity.start }
    }

    /// Compound's own choices: how far apart two copies of one run may start, and how much their length may differ.
    static let startTolerance: TimeInterval = 5 * 60
    static let lengthTolerance = 0.1

    static func isCopy(_ one: HealthActivity, of other: HealthActivity) -> Bool {
        guard one.kind == other.kind, one.source != other.source else { return false }
        guard abs(one.start.timeIntervalSince(other.start)) <= startTolerance else { return false }
        return abs(one.duration - other.duration) <= max(one.duration, other.duration) * lengthTolerance
    }

    /// The workout that was under way for at least half of a lift the watch saved.
    private static func workout(like activity: HealthActivity, in workouts: [WorkoutSessionModel]) -> WorkoutSessionModel? {
        guard activity.kind == .lift else { return nil }
        return workouts.first { workout in
            guard let ended = workout.endedAt else { return false }
            let shared = min(ended, activity.end).timeIntervalSince(max(workout.dateCreated, activity.start))
            return shared > 0 && shared >= activity.end.timeIntervalSince(activity.start) / 2
        }
    }
}
