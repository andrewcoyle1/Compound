//
//  FirestoreContractTests+WorkoutNotes.swift
//  CompoundUnitTests
//
//  The contract cases for a workout's private notes. See FirestoreContractTests.swift.
//

import Foundation
import Testing
import FirebaseFirestore
@testable import Compound

extension FirestoreContractTests {

    /// Checked by the rule, and read by name in `functions/coach.js`.
    static func workoutNotesContracts() throws -> [Contract] {
        [
            try contract(
                WorkoutNotes.self, directory: "workout_notes",
                full: Samples.fullWorkoutNotes, minimal: Samples.minimalWorkoutNotes,
                namedFields: ["session_id", "author_id", "notes", "exercise_notes"]
            )
        ]
    }
}

extension Samples {

    static let fullWorkoutNotes = WorkoutNotes(
        sessionId: "session_contract_full",
        authorId: "user_contract_full",
        notes: "Felt strong",
        exerciseNotes: ["exercise_contract_full": "Grip slipped", "exercise_contract_minimal": ""],
        dateModified: date("2026-10-12T18:35:10.500Z")
    )

    static let minimalWorkoutNotes = WorkoutNotes(
        sessionId: "session_contract_minimal",
        authorId: "user_contract_minimal",
        dateModified: date("2026-10-13T08:00:00.000Z")
    )
}
