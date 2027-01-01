//
//  MethodInfo+Progress.swift
//  Compound
//
//  How Everything You Track picks what it puts first.
//

import Foundation

// Each summary is one localized sentence group, kept on one line so it extracts as one string.
// swiftlint:disable line_length
extension MethodInfo {
    static var allProgress: [MethodInfo] { [worthALook] }

    static let worthALook = MethodInfo(
        id: "progress.worthALook",
        title: "Worth a Look",
        summary: "Up to three things, in this order: what you burn, when it moved by more than its own give or take over the time picked; a new best of the lift you train most, in the last 28 days; the muscles you trained in the last 7 days that got under 10 hard sets; and your protein, when you reached it on fewer than 5 of the last 7 days. Your weight is left out because the Progress tab starts with it. Under each group, the biggest change comes first, as a share of the figure it started from.",
        formula: """
        moved = |change| > 1.28 × √(SD first² + SD last²)
        new best = highest estimated one-rep max, or most reps,
                   after at least 3 earlier days
        short muscle = 0 < hard sets in 7 days < 10
        protein reached = grams ≥ 0.9 × target
        size of a change = |change| ÷ where it started
        """,
        limitations: "Only your weight and what you burn come with a give or take. Nothing published says how much your lifts, tape, body fat or steps vary from day to day by themselves, so their changes are shown and not judged. A big share isn't a better or a more important change.",
        ownChoices: "The order, the three places, the 28 days, the 3 earlier days, the 5 of 7 days, the nine tenths of your protein target and ranking by share are Compound's own choices. No study sets them. Only the give or take and the 10 to 20 sets rest on research.",
        citations: [.schneditz2023, .pelland2026, .schoenfeld2017, .bazvalle2022]
    )
}
// swiftlint:enable line_length
