//
//  FirestoreContractTests+FriendStatus.swift
//  CompoundUnitTests
//
//  The contract cases for what someone tells their friends. See FirestoreContractTests.swift.
//

import Foundation
@testable import Compound

extension FirestoreContractTests {

    /// Checked by the rule in `firestore.rules`.
    static func friendStatusContracts() throws -> [Contract] {
        [
            try contract(
                FriendStatus.self, directory: "friend_status",
                full: FriendStatus(awayUntil: Samples.date("2026-10-20T23:00:00.000Z")), minimal: FriendStatus(),
                namedFields: ["away_until"]
            )
        ]
    }
}
