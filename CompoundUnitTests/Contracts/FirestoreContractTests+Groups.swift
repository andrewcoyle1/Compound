//
//  FirestoreContractTests+Groups.swift
//  CompoundUnitTests
//

import Foundation
@testable import Compound

extension FirestoreContractTests {

    /// `groups/{id}` and each member's week under it.
    static func groupContracts() throws -> [Contract] {
        let created = Samples.date("2027-01-02T18:20:00.750Z")
        return [
            try contract(
                FriendGroup.self, directory: "group",
                full: FriendGroup(
                    id: "group_contract_full", ownerId: "user_contract_full", name: "Garage Crew",
                    memberIds: ["user_contract_full", "user_contract_friend"], invitedIds: ["user_contract_asked"], dateCreated: created
                ),
                minimal: FriendGroup(
                    id: "group_contract_minimal", ownerId: "user_contract_full", name: "Garage Crew",
                    memberIds: ["user_contract_full"], dateCreated: created
                ),
                namedFields: ["owner_id", "member_ids", "invited_ids"]
            ),
            try contract(
                GroupWeek.self, directory: "group_week",
                full: GroupWeek(
                    trainedAt: [Samples.date("2027-01-02T07:05:00.000Z"), Samples.date("2027-01-04T18:40:12.500Z")], goal: 4
                ),
                minimal: GroupWeek(trainedAt: [], goal: 3),
                namedFields: ["trained_at", "goal"]
            )
        ]
    }
}
