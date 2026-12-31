//
//  MacroHeader.swift
//  Compound
//
//  Created by Andrew Coyle on 12/03/2026.
//

/// The one calculation left of the old macro header, shared by the screens that say what is left.
enum MacroHeader {

    /// How much of `target` is left.
    ///
    /// Clamped at zero unless the user asked for overages, in which case it keeps going: a target
    /// exceeded by 20 reads "-20 left" rather than "0 left", which says nothing about how far past
    /// it they are.
    static func remaining(total: Double, target: Double, showOverages: Bool) -> Double {
        showOverages ? target - total : max(target - total, 0)
    }
}
