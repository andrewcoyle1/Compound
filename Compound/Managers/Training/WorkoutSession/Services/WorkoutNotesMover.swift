//
//  WorkoutNotesMover.swift
//  Compound
//
//  Takes the notes older versions saved inside a workout out to `users/{uid}/workout_notes`. Each workout is read and
//  written on the server in one step, so a change made on another device meanwhile is kept. Offline it does nothing, and
//  the next launch tries again.
//

@preconcurrency import FirebaseFirestore
import Foundation

@MainActor
protocol WorkoutNotesMoving {
    func moveNotes(ofSession id: String, userId: String) async throws
}

struct FirebaseWorkoutNotesMover: WorkoutNotesMoving {

    func moveNotes(ofSession id: String, userId: String) async throws {
        let user = Firestore.firestore().collection("users").document(userId)
        let session = user.collection("workout_sessions").document(id)
        let notes = user.collection("workout_notes").document(id)
        _ = try await Firestore.firestore().runTransaction { @Sendable transaction, failure in
            do {
                guard let stored = try transaction.getDocument(session).data(),
                      let move = WorkoutNotesMove(session: stored, id: id, userId: userId) else { return nil }
                transaction.setData(move.notes, forDocument: notes, merge: true)
                transaction.updateData(move.session, forDocument: session)
            } catch {
                failure?.pointee = error as NSError
            }
            return nil
        }
    }
}

/// What moving one workout's notes writes, from its document as stored. Nil when it has none.
struct WorkoutNotesMove {
    let notes: [String: Any]
    /// The fields to change in the workout. Everything else in it is left alone.
    let session: [String: Any]

    init?(session stored: [String: Any], id: String, userId: String) {
        var exercises = stored["exercises"] as? [[String: Any]] ?? []
        var byExercise: [String: String] = [:]
        for index in exercises.indices {
            guard let note = exercises[index].removeValue(forKey: "notes") as? String, !note.isEmpty,
                  let exerciseId = exercises[index]["id"] as? String else { continue }
            byExercise[exerciseId] = note
        }
        let note = (stored["notes"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        guard note != nil || !byExercise.isEmpty else { return nil }

        var notes: [String: Any] = ["session_id": id, "author_id": userId, "date_modified": stored["date_modified"] ?? Timestamp()]
        if let note { notes["notes"] = note }
        if !byExercise.isEmpty { notes["exercise_notes"] = byExercise }
        self.notes = notes
        var session: [String: Any] = ["notes": FieldValue.delete()]
        if !byExercise.isEmpty { session["exercises"] = exercises }
        self.session = session
    }
}
