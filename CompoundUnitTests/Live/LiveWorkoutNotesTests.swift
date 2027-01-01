//
//  LiveWorkoutNotesTests.swift
//  CompoundUnitTests
//
//  Moving the notes an older version left inside a workout, against the development Firebase and its deployed rules.
//  Skipped unless asked for: docs/specs/swiftui/building.md, "Tests against the development Firebase".
//

@preconcurrency import FirebaseFirestore
import Foundation
import Testing
@testable import Compound

@MainActor
@Suite("Live workout notes", .serialized, .enabled(if: LiveFirebase.mode == "1"))
struct LiveWorkoutNotesTests {

    private func exercise(_ id: String, index: Int, note: String?, by author: String) -> WorkoutExerciseModel {
        WorkoutExerciseModel(
            id: id, authorId: author, templateId: "bench_press", name: id, trackingMode: .weightReps, index: index, notes: note,
            sets: [WorkoutSetModel(id: "\(id)-1", authorId: author, index: 1, reps: 8, weightKg: 60, isWarmup: false, dateCreated: Date())]
        )
    }

    @Test("An older version's notes move out whole, stay on the screens, and nobody else can read them")
    func movesOldNotes() async throws {
        let live = try await LiveFirebase.start()
        _ = try await live.friendTrains()
        let old = WorkoutSessionModel(
            authorId: live.reader, name: "Old", dateCreated: Date(), endedAt: Date(), notes: "Felt strong",
            exercises: [
                exercise("bench", index: 1, note: "Grip slipped", by: live.reader),
                exercise("row", index: 2, note: nil, by: live.reader)
            ]
        )
        let plain = WorkoutSessionModel(authorId: live.reader, name: "No notes", dateCreated: Date(), endedAt: Date(), exercises: [])
        for session in [old, plain] {
            var document = try Firestore.Encoder().encode(session)
            // A field this version doesn't know has to survive.
            document["from_a_later_version"] = "kept"
            try await live.firestore.document("users/\(live.reader)/workout_sessions/\(session.id)").setData(document)
        }
        let before = try #require(try await live.mineOnServer("workout_sessions/\(old.id)"))
        let plainBefore = try #require(try await live.mineOnServer("workout_sessions/\(plain.id)"))

        var app = try await live.app()
        let moved = try await movedNotes(of: old.id, in: live)

        // Every word moved, and nothing else in the workout changed.
        #expect(moved?["notes"] as? String == "Felt strong")
        #expect(moved?["exercise_notes"] as? [String: String] == ["bench": "Grip slipped"])
        var expected = before
        expected["notes"] = nil
        var exercises = try #require(before["exercises"] as? [[String: Any]])
        for index in exercises.indices { exercises[index]["notes"] = nil }
        expected["exercises"] = exercises
        let after = try #require(try await live.mineOnServer("workout_sessions/\(old.id)"))
        #expect(NSDictionary(dictionary: after) == NSDictionary(dictionary: expected))
        let plainAfter = try #require(try await live.mineOnServer("workout_sessions/\(plain.id)"))
        #expect(NSDictionary(dictionary: plainAfter) == NSDictionary(dictionary: plainBefore))
        #expect(try await live.mineOnServer("workout_notes/\(plain.id)") == nil)

        // The screens still show them, now and after the next launch.
        #expect(await TestManagers.eventually { shows(app, old.id, note: "Felt strong", bench: "Grip slipped") })
        app.signOut()
        app = try await live.app(isNewUser: false)
        #expect(await TestManagers.eventually { shows(app, old.id, note: "Felt strong", bench: "Grip slipped") })

        let refusal = await #expect(throws: (any Error).self) {
            _ = try await live.onServer("users/\(live.reader)/workout_notes/\(old.id)")
        }
        #expect((refusal as? NSError)?.code == FirestoreErrorCode.permissionDenied.rawValue)

        // One changed and one cleared, which the server and the next launch keep.
        var edited = try #require(app.sessions.workoutSessions.first { $0.id == old.id })
        edited.notes = "Felt great"
        edited.exercises[0].notes = nil
        try await app.sessions.saveWorkoutSession(edited)
        try await live.goOnline()
        app.signOut()
        app = try await live.app(isNewUser: false)
        #expect(await TestManagers.eventually { shows(app, old.id, note: "Felt great", bench: nil) })
        #expect(try await live.mineOnServer("workout_sessions/\(old.id)")?["notes"] == nil)

        app.signOut()
        try await live.cleanUp()
    }

    /// Asks the server once a second, for up to 30 seconds: the app moves them after it has loaded.
    private func movedNotes(of id: String, in live: LiveFirebase) async throws -> [String: Any]? {
        for _ in 0..<30 {
            if let moved = try await live.mineOnServer("workout_notes/\(id)") { return moved }
            try await Task.sleep(for: .seconds(1))
        }
        return nil
    }

    private func shows(_ app: LiveFirebase.App, _ id: String, note: String?, bench: String?) -> Bool {
        guard let session = app.sessions.workoutSessions.first(where: { $0.id == id }) else { return false }
        return session.notes == note && session.exercises.first { $0.id == "bench" }?.notes == bench
    }
}
