//
//  FirebaseGroupService.swift
//  Compound
//
//  Groups live at `groups/{id}` and each member's week at `groups/{id}/weeks/{uid}`, which only that member
//  writes and only members read. The server asks for nobody: `onGroupChanged` tells those asked.
//

@preconcurrency import FirebaseFirestore

@MainActor
struct FirebaseGroupService: GroupService {

    private var collection: CollectionReference { Firestore.firestore().collection("groups") }

    private func weeks(_ groupId: String) -> CollectionReference { collection.document(groupId).collection("weeks") }

    func fetchGroups(userId: String) async throws -> [FriendGroup] { try await groups(where: .memberIds, contains: userId) }

    func fetchInvitations(userId: String) async throws -> [FriendGroup] { try await groups(where: .invitedIds, contains: userId) }

    private func groups(where key: FriendGroup.CodingKeys, contains userId: String) async throws -> [FriendGroup] {
        let snapshot = try await collection.whereField(key.rawValue, arrayContains: userId).getDocuments()
        return snapshot.documents.compactMap { try? $0.data(as: FriendGroup.self) }
    }

    func fetchGroup(id: String) async throws -> FriendGroup {
        try await collection.document(id).getDocument().data(as: FriendGroup.self)
    }

    func fetchWeeks(groupId: String) async throws -> [String: GroupWeek] {
        let snapshot = try await weeks(groupId).getDocuments()
        var result: [String: GroupWeek] = [:]
        for document in snapshot.documents {
            if let week = try? document.data(as: GroupWeek.self) { result[document.documentID] = week }
        }
        return result
    }

    func createGroup(_ group: FriendGroup) async throws {
        collection.document(group.id).queueSet(try Firestore.Encoder().encode(group))
    }

    func ask(_ userIds: [String], into groupId: String) async throws {
        collection.document(groupId).queueUpdate([FriendGroup.CodingKeys.invitedIds.rawValue: FieldValue.arrayUnion(userIds)])
    }

    /// The one change the rules let somebody asked make: their own name from one list to the other.
    func joinGroup(id: String, userId: String) async throws {
        collection.document(id).queueUpdate([
            FriendGroup.CodingKeys.memberIds.rawValue: FieldValue.arrayUnion([userId]),
            FriendGroup.CodingKeys.invitedIds.rawValue: FieldValue.arrayRemove([userId])
        ])
    }

    /// `onGroupChanged` deletes the week of whoever left.
    func leaveGroup(_ group: FriendGroup, userId: String) async throws {
        let document = collection.document(group.id)
        guard let next = group.memberIds.first(where: { $0 != userId }) else {
            weeks(group.id).document(userId).queueDelete()
            document.queueDelete()
            return
        }
        var change: [String: Any] = [FriendGroup.CodingKeys.memberIds.rawValue: FieldValue.arrayRemove([userId])]
        if group.ownerId == userId { change[FriendGroup.CodingKeys.ownerId.rawValue] = next }
        document.queueUpdate(change)
    }

    func saveWeek(_ week: GroupWeek, groupId: String, userId: String) throws {
        weeks(groupId).document(userId).queueSet(try Firestore.Encoder().encode(week))
    }
}
