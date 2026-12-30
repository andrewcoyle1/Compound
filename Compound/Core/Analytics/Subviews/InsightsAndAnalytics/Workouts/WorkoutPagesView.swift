//
//  WorkoutPagesView.swift
//  Compound
//

import SwiftUI

/// Which sets count, on the last workout done.
struct WhatCountsView: View {
    let presenter: WorkoutPresenter

    var body: some View {
        PlanPage(title: String(localized: "Workouts"), subtitle: String(localized: "what a hard set is")) {
            StageTitle(title: String(localized: "What counts?"))
            if let last = presenter.lastTally {
                Text(verbatim: last.name).plateFont(.body).foregroundStyle(.inkSecondary)
                VStack(spacing: Spacing.l) {
                    row(Symbol.selected, String(localized: "Hard sets"), String(localized: "close to your limit"), WorkoutPresenter.sets(last.tally.hard))
                    row(Symbol.warmup, String(localized: "Warm-ups"), String(localized: "not counted"), last.tally.warmUps.formatted())
                    row(Symbol.nutrition, String(localized: "Easy sets"), String(localized: "five or more left in you"), last.tally.easy.formatted())
                }
                .padding(Spacing.l)
                .plateSurface()
            }
            ProgressNote(
                symbol: Symbol.dropSet, title: String(localized: "Drop sets add a half"),
                detail: String(localized: "Up to one extra set each."), method: .weeklyHardSets
            )
            ProgressNote(symbol: Symbol.swap, title: String(localized: "Left and right are one"), detail: String(localized: "The harder side counts."))
            ProgressNote(
                symbol: "questionmark.circle", title: String(localized: "Didn't say how hard?"), detail: String(localized: "It still counts.")
            )
        }
        .footAction(String(localized: "Got It"), symbol: Symbol.selected) { presenter.onDonePressed() }
    }

    private func row(_ symbol: String, _ title: String, _ detail: String, _ figure: String) -> some View {
        HStack(spacing: Spacing.l) {
            Image(systemName: symbol).plateFont(.plateTitle).frame(width: ControlSize.icon).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: title).plateFont(.plateTitle)
                Text(verbatim: detail).plateFont(.detail).foregroundStyle(.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: figure).plateFont(.figure)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The year so far: how many workouts each month, and what they came to.
struct WorkoutYearView: View {
    let presenter: WorkoutPresenter

    var body: some View {
        let year = presenter.year
        PlanPage(title: String(localized: "Workouts"), subtitle: String(year.year)) {
            VStack(alignment: .leading, spacing: 0) {
                HeadlineFigure(value: year.count.formatted(), unit: String(localized: "workouts"))
                if let often = year.oftenAWeek {
                    Text("Most often \(often) a week").plateFont(.body).foregroundStyle(.inkSecondary)
                }
            }
            .accessibilityElement(children: .combine)
            MonthBars(counts: year.months, current: year.thisMonth)
            if year.count > 0 { rows(year) }
        }
        .footAction(String(localized: "Close"), symbol: Symbol.selected) { presenter.onDonePressed() }
    }

    @ViewBuilder
    private func rows(_ year: WorkoutYear) -> some View {
        ProgressNote(
            symbol: Symbol.workout, title: String(localized: "\(WorkoutPresenter.sets(year.hardSets)) hard sets"),
            detail: year.bestMonth.map { String(localized: "most in \(MonthBars.name($0))") }, method: .weeklyHardSets
        )
        if year.timedWorkouts > 0 {
            ProgressNote(
                symbol: Symbol.duration, title: String(localized: "\(Int((year.minutes / 60).rounded())) hours"),
                detail: String(localized: "\(Int((year.minutes / Double(year.timedWorkouts)).rounded())) minutes a workout")
            )
        }
        if let lifted = LiftedWeight.short(year.kilograms, isPounds: presenter.isPounds) {
            ProgressNote(
                symbol: Symbol.scaleWeight, title: String(localized: "\(lifted) lifted"),
                detail: String(localized: "Your own body weight isn't in it.")
            )
        }
    }
}

/// Twelve bars, the month under way black.
private struct MonthBars: View {
    let counts: [Int]
    let current: Int?

    private enum Metrics {
        static let height: CGFloat = 170
        static let least: CGFloat = 4
        static let gap: CGFloat = 6
    }

    private static let symbols = Calendar.current.standaloneMonthSymbols
    private static let letters = Calendar.current.veryShortStandaloneMonthSymbols

    static func name(_ month: Int) -> String { symbols.indices.contains(month) ? symbols[month] : "" }

    var body: some View {
        let top = max(counts.max() ?? 0, 1)
        HStack(alignment: .bottom, spacing: Metrics.gap) {
            ForEach(Array(counts.enumerated()), id: \.offset) { month, count in
                let isNow = month == current
                VStack(spacing: Spacing.xs) {
                    Text(verbatim: count > 0 ? count.formatted() : " ").plateFont(.noteStrong)
                    RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                        .fill(isNow ? AnyShapeStyle(.tint) : AnyShapeStyle(count > 0 ? Color.doneMark : .quietFill))
                        .frame(height: max(Metrics.height * CGFloat(count) / CGFloat(top), Metrics.least))
                    Text(verbatim: Self.letters.indices.contains(month) ? Self.letters[month] : "").plateFont(.noteStrong)
                }
                .foregroundStyle(isNow ? .inkPrimary : .inkSecondary)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: Self.name(month)))
                .accessibilityValue(Text("\(count) workouts"))
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}
