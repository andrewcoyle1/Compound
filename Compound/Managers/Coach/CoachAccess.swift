//
//  CoachAccess.swift
//  Compound
//

import Foundation

/// Who the app offers the coach to.
enum CoachAccess {

    /// The one switch for the coach. Off for everyone (owner, 31 Dec 2026): no screen offers it, names it or
    /// has a setting for it. Its code, its saved chats and its stored settings stay. AI reading of meals and
    /// labels is separate and stays on.
    static let isReleased = false

    /// Once released, only for someone who agreed that it may read their data, and who hasn't switched it
    /// off. Everyone else sees it in Settings alone, where they can agree.
    static func isOffered(isReleased: Bool = CoachAccess.isReleased, hasConsented: Bool, isOn: Bool) -> Bool {
        isReleased && hasConsented && isOn
    }
}
