//
//  FirebaseChallengeService.swift
//  Compound
//

import Foundation
import FirebaseFirestore

@MainActor
final class FirebaseChallengeService: ChallengeService {

    private var collection: CollectionReference {
        Firestore.firestore().collection("challenges")
    }

    func fetchChallenges(userId: String) async throws -> [ChallengeModel] {
        try await challenges(where: .memberIds, contains: userId)
    }

    func fetchInvitations(userId: String) async throws -> [ChallengeModel] {
        try await challenges(where: .invitedIds, contains: userId)
    }

    private func challenges(where key: ChallengeModel.CodingKeys, contains userId: String) async throws -> [ChallengeModel] {
        let snapshot = try await collection.whereField(key.rawValue, arrayContains: userId).getDocuments()
        return snapshot.documents.compactMap { try? $0.data(as: ChallengeModel.self) }
    }

    func fetchChallenge(id: String) async throws -> ChallengeModel {
        try await collection.document(id).getDocument(as: ChallengeModel.self)
    }

    func fetchProgress(challengeId: String) async throws -> [String: ChallengeProgressModel] {
        let snapshot = try await collection.document(challengeId).collection("progress").getDocuments()
        var result: [String: ChallengeProgressModel] = [:]
        for document in snapshot.documents {
            if let progress = try? document.data(as: ChallengeProgressModel.self) {
                result[document.documentID] = progress
            }
        }
        return result
    }

    func createChallenge(_ challenge: ChallengeModel) async throws {
        let data = try Firestore.Encoder().encode(challenge)
        collection.document(challenge.id).queueSet(data)
    }

    /// The one change the rules let somebody asked make: their own name from one list to the other.
    func joinChallenge(id: String, userId: String) async throws {
        collection.document(id).queueUpdate([
            ChallengeModel.CodingKeys.memberIds.rawValue: FieldValue.arrayUnion([userId]),
            ChallengeModel.CodingKeys.invitedIds.rawValue: FieldValue.arrayRemove([userId])
        ])
    }

    func leaveChallenge(id: String, userId: String) async throws {
        collection.document(id).queueUpdate([
            ChallengeModel.CodingKeys.memberIds.rawValue: FieldValue.arrayRemove([userId])
        ])
    }
}
