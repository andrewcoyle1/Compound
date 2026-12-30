//
//  FirebaseShareService.swift
//  Compound
//

import Foundation
import FirebaseFirestore

@MainActor
final class FirebaseShareService: ShareService {

    private var collection: CollectionReference {
        Firestore.firestore().collection("shares")
    }

    func sendShare(_ share: ShareModel) async throws {
        let data = try Firestore.Encoder().encode(share)
        collection.document(share.id).setData(data, completion: FirestoreWriter.reportingRefusal)
    }

    func fetchShare(id: String) async throws -> ShareModel {
        try await collection.document(id).getDocument(as: ShareModel.self)
    }

    func updateShareStatus(_ status: ShareModel.Status, id: String) async throws {
        collection.document(id).updateData([ShareModel.CodingKeys.status.rawValue: status.rawValue], completion: FirestoreWriter.reportingRefusal)
    }
}
