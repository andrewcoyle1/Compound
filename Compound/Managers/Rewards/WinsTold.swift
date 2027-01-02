//
//  WinsTold.swift
//  Compound
//

import Foundation

/// The wins that play only once, kept on this phone: a finished block, a challenge, the day's protein or steps.
/// Another phone may play one again, which does no harm.
struct WinsTold {
    private static let key = "wins_told"
    /// The oldest are forgotten past this. A day brings two at most.
    private static let most = 200

    let defaults: UserDefaults

    /// True the first time it is asked, and never again.
    func isFirst(_ win: String) -> Bool {
        var told = defaults.stringArray(forKey: Self.key) ?? []
        guard !told.contains(win) else { return false }
        told.append(win)
        defaults.set(Array(told.suffix(Self.most)), forKey: Self.key)
        return true
    }
}
