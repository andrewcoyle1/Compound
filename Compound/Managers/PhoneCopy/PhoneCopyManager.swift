//
//  PhoneCopyManager.swift
//  Compound
//
//  What this phone's own copy of the account knows: which logs haven't gone up yet, and whether a page is
//  stored at all. It only reads.
//

@preconcurrency import FirebaseFirestore
import Foundation

/// Logged here and not in the account yet.
struct UnsentWork: Equatable {
    struct Workout: Equatable, Identifiable {
        let id: String
        let name: String
        let date: Date
    }

    var workouts: [Workout] = []
    var meals = 0
    var weighIns = 0

    var isEmpty: Bool { workouts.isEmpty && meals == 0 && weighIns == 0 }
}

@MainActor
protocol PhoneCopyService {
    func unsentWork(userId: String) async -> UnsentWork
    func isStored(collection: String, id: String, userId: String) async -> Bool
}

@MainActor
final class PhoneCopyManager {
    private let service: PhoneCopyService

    init(service: PhoneCopyService) { self.service = service }

    func unsentWork(userId: String) async -> UnsentWork { await service.unsentWork(userId: userId) }

    func isStored(collection: String, id: String, userId: String) async -> Bool {
        await service.isStored(collection: collection, id: id, userId: userId)
    }
}

struct MockPhoneCopyService: PhoneCopyService {
    var work = UnsentWork()
    func unsentWork(userId: String) async -> UnsentWork { work }
    func isStored(collection: String, id: String, userId: String) async -> Bool { false }
}

struct FirebasePhoneCopyService: PhoneCopyService {

    private func unsent(_ collection: String, userId: String) async -> [QueryDocumentSnapshot] {
        let kept = try? await Firestore.firestore().collection("users/\(userId)/\(collection)").getDocuments(source: .cache)
        return kept?.documents.filter { $0.metadata.hasPendingWrites } ?? []
    }

    func unsentWork(userId: String) async -> UnsentWork {
        let workouts = await unsent("workout_sessions", userId: userId) + unsent("private_workouts", userId: userId)
        return UnsentWork(
            workouts: workouts.map { document in
                UnsentWork.Workout(
                    id: document.documentID,
                    name: document.get("name") as? String ?? String(localized: "Workout"),
                    date: (document.get("date_created") as? Timestamp)?.dateValue() ?? .now
                )
            }.sorted { $0.date > $1.date },
            meals: await unsent("meal_logs", userId: userId).count,
            weighIns: await unsent("body_measurements", userId: userId).count
        )
    }

    func isStored(collection: String, id: String, userId: String) async -> Bool {
        await FirestoreWriter().stored(path: "users/\(userId)/\(collection)", id: id) == .present
    }
}

extension CoreInteractor {
    func unsentWork() async -> UnsentWork {
        guard let userId else { return UnsentWork() }
        return await phoneCopyManager.unsentWork(userId: userId)
    }
}
