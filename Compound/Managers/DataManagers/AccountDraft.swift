//
//  AccountDraft.swift
//  Compound
//

import Foundation
import SwiftfulDataManagers

/// Unfinished work kept on this device, such as a workout under way, and whose it is.
///
/// There was one copy for the whole phone, so signing in to another account offered the last one's
/// workout or meal, and finishing it saved it there. The signed-in account's draft still sits under
/// `managerKey`, where the launch reads it before anyone has signed in. Signing out puts it aside
/// under its owner's id, and their next sign-in brings it back.
@MainActor
struct AccountDraft<T: DataSyncModelProtocol> {

    let persistence: any LocalDocumentPersistence<T>
    let managerKey: String
    let owner: (T) -> String

    var current: T? { (try? persistence.getDocument(managerKey: managerKey)) ?? nil }

    func save(_ draft: T?) throws {
        try persistence.saveDocument(managerKey: managerKey, draft)
    }

    /// The draft `userId` left on this device. Another account's is put aside first: an app closed
    /// before it finished signing out, or an older version, may have left one in place.
    func signIn(userId: String) -> T? {
        if let current {
            if owner(current) == userId { return current }
            putAside()
        }
        guard let kept = try? persistence.getDocument(managerKey: key(for: userId)) else { return nil }
        // Moved back before the copy goes, so closing the app between the two loses nothing.
        guard (try? save(kept)) != nil else { return kept }
        try? persistence.saveDocument(managerKey: key(for: userId), nil)
        return kept
    }

    /// Left in place when it can't be put aside; the next sign-in tries again.
    func putAside() {
        guard let current, (try? persistence.saveDocument(managerKey: key(for: owner(current)), current)) != nil else { return }
        try? save(nil)
    }

    /// For a deleted account.
    func forget(userId: String) {
        try? persistence.saveDocument(managerKey: key(for: userId), nil)
        if let current, owner(current) == userId { try? save(nil) }
    }

    private func key(for userId: String) -> String { "\(managerKey)_\(userId)" }
}
