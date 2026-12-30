//
//  PlanEditor+Rounds.swift
//  Compound
//
//  How long a plan is.
//

import SwiftUI

extension PlanEditor {

    static let mostRounds = 16

    /// Rounds already done can't be taken off, and nor can the one under way.
    var fewestRounds: Int { hasRoundsBehind ? currentRound : 1 }

    func canStepRounds(_ step: Int) -> Bool {
        (fewestRounds...max(Self.mostRounds, rounds)).contains(rounds + step)
    }

    func stepRounds(_ step: Int) {
        guard canStepRounds(step) else { return }
        edit { $0.numMicrocycles = rounds + step }
    }

    /// "12 workouts to go, the last round easier"
    var roundsText: String {
        let count = workoutsToGo
        switch plan.deload {
        case .none: return isActive ? String(localized: "\(count) workouts to go") : String(localized: "\(count) workouts")
        case .start: return isActive ? String(localized: "\(count) workouts to go") : String(localized: "\(count) workouts, the first round easier")
        case .end:
            return isActive ? String(localized: "\(count) workouts to go, the last round easier") : String(localized: "\(count) workouts, the last round easier")
        }
    }
}

/// A plan's rounds in a row: done, under way, to come, and the easier one.
struct PlanRoundsStrip: View {
    let editor: PlanEditor

    var body: some View {
        // As many across as there is room for, and then another row.
        LazyVGrid(columns: [GridItem(.adaptive(minimum: PlateMetrics.target), spacing: Spacing.xs)], spacing: Spacing.xs) {
            ForEach(1...editor.rounds, id: \.self) { round in chip(round) }
        }
        .accessibilityHidden(true)
    }

    private func chip(_ round: Int) -> some View {
        let isDone = editor.isActive && round < editor.currentRound
        let isNow = editor.isActive && round == editor.currentRound
        return Group {
            if isDone {
                Image(systemName: Symbol.selected)
            } else if editor.isEasy(round) {
                Text("Easy", comment: "The easier round of a plan, on a small square.")
            } else {
                Text(verbatim: round.formatted())
            }
        }
        .plateFont(.detailStrong)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .padding(.horizontal, Spacing.xxs)
        .frame(maxWidth: .infinity, minHeight: PlateMetrics.target)
        .plateSurface(isNow ? .picked : isDone ? .done : .surface, radius: Radius.m)
    }
}
