//
//  WorkoutMover.swift
//  Compound
//
//  Takes a workout from `workout_sessions` to `private_workouts` or back, in one write, so that the server never
//  has it in both places or in neither. The write is queued on the phone, as every other save is.
//

@preconcurrency import FirebaseFirestore
import Foundation
import SwiftfulDataManagersFirebase

@MainActor
protocol WorkoutMoving {
    func move(_ session: WorkoutSessionModel, toPrivate: Bool) throws
}

struct FirebaseWorkoutMover: WorkoutMoving {
    let userId: () -> String?

    func move(_ session: WorkoutSessionModel, toPrivate: Bool) throws {
        guard let userId = userId() else { throw FirebaseServiceError.collectionPathNotAvailable }
        let user = Firestore.firestore().collection("users").document(userId)
        let shared = user.collection("workout_sessions").document(session.id)
        let kept = user.collection("private_workouts").document(session.id)

        var moved = session
        // The likes were given to a workout nobody else can see any more.
        if toPrivate { moved.likedByUserIds = [] }
        let batch = Firestore.firestore().batch()
        batch.setData(try Firestore.Encoder().encode(moved), forDocument: toPrivate ? kept : shared)
        batch.deleteDocument(toPrivate ? shared : kept)
        batch.queueCommit()
    }
}
