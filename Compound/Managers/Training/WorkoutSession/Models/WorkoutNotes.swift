//
//  WorkoutNotes.swift
//  Compound
//

import Foundation

/// A workout's own words: its note and each exercise's. They are kept in `users/{uid}/workout_notes`, which only their
/// author can read, because a follower's app downloads the whole workout document, notes included.
///
/// A cleared note is stored as an empty string. Saves merge, so a note this device hasn't read yet is never lost to one it has.
struct WorkoutNotes: DataSyncModelProtocol, Equatable {
    var id: String { sessionId }
    let sessionId: String
    let authorId: String
    var notes: String?
    /// By `WorkoutExerciseModel.id`.
    var exerciseNotes: [String: String]?
    var dateModified: Date

    enum CodingKeys: String, CodingKey {
        case sessionId = "session_id"
        case authorId = "author_id"
        case notes
        case exerciseNotes = "exercise_notes"
        case dateModified = "date_modified"
    }

    var eventParameters: [String: Any] {
        ["workout_notes_session_id": sessionId]
    }

    static var mock: Self {
        WorkoutNotes(sessionId: "session-1", authorId: "user-1", notes: "Felt strong", exerciseNotes: nil, dateModified: .now)
    }
}

extension WorkoutNotes {
    /// What saving `session` writes, or nil when its notes are already `stored`. A note that is stored and no longer in the
    /// session is written empty.
    init?(saving session: WorkoutSessionModel, over stored: WorkoutNotes?) {
        var byExercise = (stored?.exerciseNotes ?? [:]).mapValues { _ in "" }
        for exercise in session.exercises {
            if let note = exercise.notes, !note.isEmpty { byExercise[exercise.id] = note }
        }
        let note = session.notes ?? (stored?.notes == nil ? nil : "")
        let isStored = (note ?? "") == (stored?.notes ?? "") && byExercise == (stored?.exerciseNotes ?? [:])
        guard !isStored else { return nil }
        self.init(
            sessionId: session.id,
            authorId: session.authorId,
            notes: note,
            exerciseNotes: byExercise.isEmpty ? nil : byExercise,
            dateModified: session.dateModified
        )
    }
}

extension WorkoutSessionModel {
    var hasNotes: Bool {
        notes?.isEmpty == false || exercises.contains { $0.notes?.isEmpty == false }
    }

    /// The workout as others may read it.
    var withoutNotes: WorkoutSessionModel {
        var session = self
        session.notes = nil
        for index in session.exercises.indices { session.exercises[index].notes = nil }
        return session
    }

    /// A note still in the workout itself was written by an older version after the last save here, so it wins.
    func adding(_ stored: WorkoutNotes?) -> WorkoutSessionModel {
        guard let stored else { return self }
        func text(_ own: String?, _ kept: String?) -> String? {
            if let own, !own.isEmpty { return own }
            return kept?.isEmpty == false ? kept : nil
        }
        var session = self
        session.notes = text(notes, stored.notes)
        for index in session.exercises.indices {
            let exercise = session.exercises[index]
            session.exercises[index].notes = text(exercise.notes, stored.exerciseNotes?[exercise.id])
        }
        return session
    }
}
