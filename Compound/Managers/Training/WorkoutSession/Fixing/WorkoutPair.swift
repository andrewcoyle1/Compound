//
//  WorkoutPair.swift
//  Compound
//
//  Two finished workouts that look like one: the same one saved twice, or one that was finished too soon
//  and begun again. The app only asks. How close is close enough is Compound's own choice.
//

import Foundation

struct WorkoutPair: Identifiable, Equatable {
    enum Kind { case twice, parts }

    /// The one that began first.
    let first: WorkoutSessionModel
    let second: WorkoutSessionModel
    let kind: Kind

    var id: String { "\(first.id)|\(second.id)" }

    /// The most time between two parts of one workout.
    static let longestBreak: TimeInterval = 30 * 60
    /// How much of the shorter one lies inside the longer one, when they are the same.
    static let sharedTime = 0.5

    /// The latest first.
    static func all(in sessions: [WorkoutSessionModel]) -> [WorkoutPair] {
        let ordered = sessions.filter(\.isFinishedWorkout).sorted { $0.dateCreated < $1.dateCreated }
        return zip(ordered, ordered.dropFirst()).compactMap(make).reversed()
    }

    private static func make(_ first: WorkoutSessionModel, _ second: WorkoutSessionModel) -> WorkoutPair? {
        guard let firstEnd = first.endedAt, let secondEnd = second.endedAt else { return nil }
        let shared = min(firstEnd, secondEnd).timeIntervalSince(second.dateCreated)
        let shorter = min(firstEnd.timeIntervalSince(first.dateCreated), secondEnd.timeIntervalSince(second.dateCreated))
        if shared > 0 {
            return shorter > 0 && shared >= shorter * sharedTime ? WorkoutPair(first: first, second: second, kind: .twice) : nil
        }
        let isSame = first.name == second.name || (first.workoutTemplateId != nil && first.workoutTemplateId == second.workoutTemplateId)
        return isSame && -shared <= longestBreak ? WorkoutPair(first: first, second: second, kind: .parts) : nil
    }

    // MARK: - The same one twice

    /// The one worth keeping: it holds more sets.
    var fuller: WorkoutSessionModel { second.loggedSetCount > first.loggedSetCount ? second : first }
    var emptier: WorkoutSessionModel { fuller.id == first.id ? second : first }

    /// How long both were running.
    var overlap: TimeInterval {
        guard let firstEnd = first.endedAt, let secondEnd = second.endedAt else { return 0 }
        return max(0, min(firstEnd, secondEnd).timeIntervalSince(second.dateCreated))
    }

    // MARK: - Two parts of one

    var breakBetween: TimeInterval { max(0, first.endedAt.map { second.dateCreated.timeIntervalSince($0) } ?? 0) }

    /// The first part with the second's sets, ended when the second did. The time between counts as a pause.
    var joined: WorkoutSessionModel {
        var whole = first
        var exercises = first.exercises
        for exercise in second.exercises {
            let place = exercises.firstIndex {
                $0.templateId == exercise.templateId && $0.trackingMode == exercise.trackingMode && $0.loadsPerSet == exercise.loadsPerSet
            }
            if let place {
                let known = Set(exercises[place].sets.map(\.id))
                exercises[place].sets += exercise.sets.filter { !known.contains($0.id) }
                for index in exercises[place].sets.indices { exercises[place].sets[index].index = index + 1 }
                exercises[place].notes = Self.together(exercises[place].notes, exercise.notes)
            } else {
                var added = exercise
                added.index = exercises.count + 1
                exercises.append(added)
            }
        }
        if let end = second.endedAt {
            whole.endSession(at: end, pausedSeconds: (first.pausedSeconds ?? 0) + breakBetween + (second.pausedSeconds ?? 0))
        }
        whole.updateExercises(exercises)
        whole.notes = Self.together(first.notes, second.notes)
        // Whichever part Strava has, so that the workout isn't sent as a new one.
        whole.stravaActivityId = first.stravaActivityId ?? second.stravaActivityId
        return whole
    }

    private static func together(_ first: String?, _ second: String?) -> String? {
        let notes = [first, second].compactMap { $0 }.filter { !$0.isEmpty }
        return notes.isEmpty ? nil : notes.joined(separator: "\n")
    }
}
