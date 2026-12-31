//
//  WorkoutFix.swift
//  Compound
//
//  Putting a finished workout right: one set's figures, a set that was forgotten, one too many, another
//  exercise, or a clock left running. Only what is touched changes. Pure, so each rule is tested without
//  a screen.
//

import Foundation

enum WorkoutFix {

    // MARK: - Sets

    /// The figures of `set` in place of the ones it was saved with. Everything else about it stays.
    static func replacing(_ set: WorkoutSetModel, in exerciseId: String, of session: inout WorkoutSessionModel) {
        edit(exerciseId, of: &session) { exercise in
            guard let index = exercise.sets.firstIndex(where: { $0.id == set.id }) else { return }
            exercise.sets[index].weightKg = set.weightKg
            exercise.sets[index].level = set.level
            exercise.sets[index].reps = set.reps
            exercise.sets[index].durationSec = set.durationSec
            exercise.sets[index].distanceMeters = set.distanceMeters
        }
    }

    /// The set that would be added to an exercise: like its last one, done when the workout ended,
    /// never today. `nil` when the exercise has no set to be like.
    static func nextSet(of exercise: WorkoutExerciseModel, in session: WorkoutSessionModel, id: String = UUID().uuidString) -> WorkoutSetModel? {
        guard let last = exercise.sets.last(where: { !$0.isWarmup && !$0.isSubSet && $0.completedAt != nil }) ?? exercise.sets.last else { return nil }
        let end = session.endedAt ?? last.completedAt ?? session.dateCreated
        var set = WorkoutSetModel(
            id: id,
            authorId: last.authorId,
            index: exercise.sets.count + 1,
            reps: last.reps,
            weightKg: last.weightKg,
            durationSec: last.durationSec,
            distanceMeters: last.distanceMeters,
            // One half of a pair can't be added alone.
            side: last.side == nil ? nil : .both,
            bands: last.bands,
            isWarmup: false,
            completedAt: end,
            dateCreated: end
        )
        set.weightUnit = last.weightUnit
        set.loadCount = last.loadCount
        set.machineBaseKg = last.machineBaseKg
        set.level = last.level
        return set
    }

    static func adding(_ set: WorkoutSetModel, to exerciseId: String, of session: inout WorkoutSessionModel) {
        edit(exerciseId, of: &session) { exercise in
            guard !exercise.sets.contains(where: { $0.id == set.id }) else { return }
            exercise.sets.append(set)
        }
    }

    /// Takes a set out with its drops, its mini-sets and its other side. An exercise left without a set
    /// goes too: it wasn't done.
    static func removing(_ setId: String, from exerciseId: String, of session: inout WorkoutSessionModel) {
        edit(exerciseId, of: &session) { exercise in
            let removed = Set(ActiveWorkout.idsRemovedByDeleting(setId, in: exercise.sets))
            exercise.sets.removeAll { removed.contains($0.id) }
        }
        var exercises = session.exercises
        exercises.removeAll { $0.id == exerciseId && !$0.sets.contains { $0.completedAt != nil } }
        guard exercises.count != session.exercises.count else { return }
        for index in exercises.indices { exercises[index].index = index + 1 }
        session.updateExercises(exercises)
    }

    /// Whether taking `setId` out leaves a workout with nothing in it.
    static func isLastSet(_ setId: String, of session: WorkoutSessionModel) -> Bool {
        let logged = session.exercises.flatMap(\.sets).filter { $0.completedAt != nil && !$0.isWarmup }
        guard let exercise = session.exercises.first(where: { $0.sets.contains { $0.id == setId } }) else { return false }
        let removed = Set(ActiveWorkout.idsRemovedByDeleting(setId, in: exercise.sets))
        return logged.allSatisfy { removed.contains($0.id) }
    }

    private static func edit(_ exerciseId: String, of session: inout WorkoutSessionModel, _ change: (inout WorkoutExerciseModel) -> Void) {
        var exercises = session.exercises
        guard let place = exercises.firstIndex(where: { $0.id == exerciseId }) else { return }
        change(&exercises[place])
        for index in exercises[place].sets.indices { exercises[place].sets[index].index = index + 1 }
        guard exercises != session.exercises else { return }
        session.updateExercises(exercises)
    }

    // MARK: - Another exercise

    /// Whether the sets of `logged` can be `exercise`'s: measured alike, so that none is lost.
    static func canBe(_ exercise: ExerciseModel, _ logged: WorkoutExerciseModel) -> Bool {
        exercise.id != logged.templateId
            && WorkoutSessionModel.trackingMode(for: exercise) == logged.trackingMode
            && WorkoutSessionModel.isPerSide(exercise) == logged.isPerSide
    }

    /// How many times heavier a set's weight reads on `exercise`: half when the weight of a bar is
    /// shared between two hands, twice the other way round.
    static func weightFactor(from logged: WorkoutExerciseModel, to exercise: ExerciseModel) -> Double {
        let now = max(logged.sets.first { !$0.isWarmup }?.loadCount ?? logged.loadsPerSet ?? 1, 1)
        let then = max(SessionLoadChoice.loadsPerSet(exercise) ?? 1, 1)
        return Double(now) / Double(then)
    }

    /// The same sets under the exercise they really were. The plan keeps its own.
    static func moving(_ exerciseId: String, to exercise: ExerciseModel, of session: inout WorkoutSessionModel) {
        edit(exerciseId, of: &session) { logged in
            guard canBe(exercise, logged) else { return }
            let factor = weightFactor(from: logged, to: exercise)
            let loads = SessionLoadChoice.loadsPerSet(exercise)
            logged.templateId = exercise.id
            logged.name = exercise.name
            logged.imageName = Constants.exerciseImageName(for: exercise)
            logged.equipmentVariations = exercise.equipmentVariations
            logged.chosenVariationId = exercise.equipmentVariations.first?.id
            logged.loadsPerSet = loads
            logged.machineBaseKg = nil
            for index in logged.sets.indices {
                logged.sets[index].weightKg = logged.sets[index].weightKg.map { $0 * factor }
                logged.sets[index].loadCount = loads
                logged.sets[index].machineBaseKg = nil
            }
        }
    }

    // MARK: - The clock

    /// How long after the last set a workout can end before it looks left running.
    static let forgottenAfter: TimeInterval = 60 * 60

    static func lastLoggedAt(_ session: WorkoutSessionModel) -> Date? {
        session.exercises.flatMap(\.sets).compactMap(\.completedAt).max()
    }

    /// How long the workout took up to its last set, when it ran on for an hour or more after it.
    static func durationToLastSet(_ session: WorkoutSessionModel) -> TimeInterval? {
        guard let end = session.endedAt, let last = lastLoggedAt(session), end.timeIntervalSince(last) >= forgottenAfter else { return nil }
        let duration = last.timeIntervalSince(session.dateCreated) - (session.pausedSeconds ?? 0)
        return duration >= 60 ? duration : nil
    }

    /// Whether a workout can have been then: it started before it ended, and it has ended.
    static func canStart(at start: Date, duration: TimeInterval, now: Date) -> Bool {
        duration > 0 && start.addingTimeInterval(duration) <= now
    }

    // MARK: - Going back

    /// `session` with what a fix changed as it was `before`. What others wrote since, a like or
    /// Strava's number, stays.
    static func puttingBack(_ before: WorkoutSessionModel, in session: inout WorkoutSessionModel) {
        session.updateExercises(before.exercises)
        session.notes = before.notes
        if session.dateCreated != before.dateCreated { session.updateStart(before.dateCreated) }
        if let duration = before.activeDuration, duration != session.activeDuration { session.updateDuration(duration) }
    }
}

// MARK: - One that was never logged

extension WorkoutFix {

    /// How long a workout is taken to be when there is nothing to go by.
    static let usualDuration: TimeInterval = 45 * 60

    /// A finished workout like `last`, done from `start`. `isFilled` gives it last time's sets to put
    /// right; without it the exercises are left for the person to pick. Its own ids, no likes, no
    /// Strava activity, and no place in a plan, which goes by what was logged at the time.
    static func missed(like last: WorkoutSessionModel, at start: Date, isFilled: Bool) -> WorkoutSessionModel {
        let duration = last.activeDuration ?? usualDuration
        var missed = WorkoutSessionModel(
            authorId: last.authorId,
            name: last.name,
            workoutTemplateId: last.workoutTemplateId,
            dateCreated: start,
            endedAt: start.addingTimeInterval(duration),
            exercises: isFilled ? last.exercises.compactMap { again($0, from: last.dateCreated, to: start, within: duration) } : []
        )
        missed.gymProfileId = last.gymProfileId
        return missed
    }

    private static func again(
        _ exercise: WorkoutExerciseModel,
        from old: Date,
        to start: Date,
        within duration: TimeInterval
    ) -> WorkoutExerciseModel? {
        let logged = exercise.sets.filter { $0.completedAt != nil }
        guard !logged.isEmpty else { return nil }
        let ids = Dictionary(logged.map { ($0.id, UUID().uuidString) }, uniquingKeysWith: { first, _ in first })
        let sets = logged.enumerated().map { index, set in
            let after = min(max(0, set.completedAt?.timeIntervalSince(old) ?? 0), duration)
            var copy = WorkoutSetModel(
                id: ids[set.id] ?? UUID().uuidString,
                authorId: set.authorId,
                index: index + 1,
                reps: set.reps,
                weightKg: set.weightKg,
                durationSec: set.durationSec,
                distanceMeters: set.distanceMeters,
                side: set.side,
                kind: set.kind,
                parentSetId: set.parentSetId.flatMap { ids[$0] },
                bands: set.bands,
                isWarmup: set.isWarmup,
                completedAt: start.addingTimeInterval(after),
                dateCreated: start.addingTimeInterval(after)
            )
            copy.weightUnit = set.weightUnit
            copy.loadCount = set.loadCount
            copy.machineBaseKg = set.machineBaseKg
            copy.level = set.level
            return copy
        }
        return WorkoutExerciseModel(
            id: UUID().uuidString,
            authorId: exercise.authorId,
            templateId: exercise.templateId,
            name: exercise.name,
            trackingMode: exercise.trackingMode,
            index: exercise.index,
            imageName: exercise.imageName,
            sets: sets,
            chosenVariationId: exercise.chosenVariationId,
            equipmentVariations: exercise.equipmentVariations,
            supersetGroupId: exercise.supersetGroupId,
            restSeconds: exercise.restSeconds,
            linkURL: exercise.linkURL,
            substituteExerciseIds: exercise.substituteExerciseIds,
            weightUnit: exercise.weightUnit,
            loadsPerSet: exercise.loadsPerSet,
            machineBaseKg: exercise.machineBaseKg,
            levels: exercise.levels
        )
    }
}
