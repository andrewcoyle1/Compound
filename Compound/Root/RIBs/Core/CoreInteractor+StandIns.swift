//
//  CoreInteractor+StandIns.swift
//  Compound
//
//  Where today's workout is done, and the exercises that stand in for others there.
//

import Foundation

extension CoreInteractor {

    var standIns: [StandIn] {
        userId.map { mesocycleManager.standIns(userId: $0) } ?? []
    }

    func keepStandIns(_ new: [StandIn]) {
        guard let userId else { return }
        mesocycleManager.keepStandIns(new.reduce(standIns) { StandIns.adding($1, to: $0) }, userId: userId)
    }

    func dropStandIns(_ ids: [String]) {
        guard let userId, !ids.isEmpty else { return }
        mesocycleManager.keepStandIns(standIns.filter { !ids.contains($0.id) }, userId: userId)
    }

    /// Picked for today, else the gym the template was written for, else the usual one.
    func trainingGym(for template: WorkoutTemplateModel) -> GymProfileModel? {
        gymProfileManager.todaysGymProfile ?? template.gymProfileId.flatMap { id in gymProfiles.first { $0.id == id } } ?? workoutGymProfile
    }

    func setTodaysGym(_ gymId: String?) {
        gymProfileManager.setTodaysGym(gymId)
    }

    /// The workout as it is trained there and then.
    func standingIn(_ template: WorkoutTemplateModel, in mesocycleId: String?, microcycleIndex: Int?) -> WorkoutTemplateModel {
        StandIns.applied(
            standIns, to: template,
            at: TrainingPlace(planId: mesocycleId, round: microcycleIndex, gymId: trainingGym(for: template)?.id),
            library: allExercises
        )
    }
}
