//
//  ProgressCarouselCards.swift
//  Compound
//
//  The parts of This Week after its days: today's food, the energy balance, the training and the records.
//

import SwiftUI

private func whole(_ value: Double) -> String {
    value.formatted(.number.precision(.fractionLength(0)))
}

// MARK: - Daily nutrition

struct DailyNutritionCard: View {
    @Bindable var presenter: ProgressCarouselPresenter

    private var showsRemaining: Bool { presenter.dailyShowsRemaining }

    var body: some View {
        WeekPart(title: String(localized: "Daily Nutrition")) {
            ProgressHeadline(
                figure: showsRemaining ? presenter.caloriesRemaining.map(whole) ?? Format.placeholder : whole(presenter.caloriesConsumed),
                unit: "kcal",
                sideDetail: presenter.caloriesTarget.map { String(localized: "of \(whole($0))") }
            )
            GrowBar(
                fraction: showsRemaining ? 1 - presenter.caloriesFraction : presenter.caloriesFraction,
                color: .calories
            )
            .accessibilityHidden(true)
            PlateGrid(columns: 3) {
                ForEach(presenter.macroRows) { row in macro(row) }
            }
        } choice: {
            SegmentPills(options: [false, true], selection: $presenter.dailyShowsRemaining) {
                $0 ? String(localized: "Remaining") : String(localized: "Consumed")
            }
        }
    }

    private func macro(_ row: ProgressCarouselPresenter.MacroRow) -> some View {
        let amount = showsRemaining
            ? row.target.map { MacroHeader.remaining(total: row.consumed, target: $0, showOverages: false) } ?? 0
            : row.consumed
        let figure = row.target.map { "\(whole(amount)) / \(Format.grams($0))" } ?? Format.grams(amount)
        return VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(row.macro.title).plateFont(.noteStrong)
            GrowBar(fraction: showsRemaining ? 1 - row.fraction : row.fraction, color: row.macro.colour, height: PlateMetrics.macroBar)
            Text(verbatim: figure)
                .plateFont(.note)
                .monospacedDigit()
                .foregroundStyle(.inkSecondary)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.macro.title)
        .accessibilityValue(figure)
    }
}

// MARK: - Energy balance

struct EnergyBalanceCard: View {
    @Bindable var presenter: ProgressCarouselPresenter

    var body: some View {
        let comparison = presenter.energyComparison
        let averages = presenter.energyAverages
        WeekPart(title: String(localized: "Energy Balance"), method: .energyBalance) {
            ChartThumbnail(
                data: [presenter.energyIntakeSeries, presenter.energyComparisonSeries],
                style: .combo(lineSeries: [presenter.energyComparisonSeries.name]),
                colors: [EnergyBalanceChart.intakeColor, comparison.colour],
                height: ChartHeight.compact
            )
            .accessibilityHidden(true)
            Text("Last \(ProgressCarouselPresenter.energyDayCount) Days").plateFont(.note).foregroundStyle(.inkSecondary)
            // What was eaten less what it is against, averaged over the days something was logged.
            PlateGrid(columns: 3) {
                figure(String(localized: "Nutrition"), averages?.intake, EnergyBalanceChart.intakeColor)
                figure(comparison.title, averages?.comparison, comparison.colour)
                figure(String(localized: "Difference"), averages.map { $0.intake - $0.comparison }, nil)
            }
        } choice: {
            SegmentPills(
                options: ProgressCarouselPresenter.EnergyComparison.allCases,
                selection: $presenter.energyComparison,
                title: \.title
            )
        }
    }

    private func figure(_ name: String, _ value: Double?, _ color: Color?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: value.map(whole) ?? Format.placeholder)
                .plateFont(.figureSmall)
                .contentTransition(.numericText())
            HStack(spacing: Spacing.xs) {
                if let color { Circle().fill(color).frame(width: Spacing.s, height: Spacing.s) }
                Text(verbatim: name).plateFont(.note).foregroundStyle(.inkSecondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Weekly workouts

struct WeeklyWorkoutsCard: View {
    @Bindable var presenter: ProgressCarouselPresenter

    var body: some View {
        let tally = presenter.workoutTally
        let target = presenter.workoutTarget
        WeekPart(title: String(localized: "Weekly Workouts")) {
            PlateGrid(columns: 3) {
                part(tally.sets, target?.sets, String(localized: "Sets"))
                part(tally.exercises, target?.exercises, String(localized: "Exercises"))
                part(tally.muscles, target?.muscles, String(localized: "Muscles"))
            }
        } choice: {
            // Without a plan there is nothing to narrow to, and nothing to aim at.
            if presenter.hasActiveProgram {
                SegmentPills(
                    options: ProgressCarouselPresenter.WorkoutScope.allCases,
                    selection: $presenter.workoutScope,
                    title: \.title
                )
            }
        }
    }

    private func part(_ value: Int, _ target: Int?, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(verbatim: title).plateFont(.noteStrong)
            Figure(value.formatted(), font: .figure)
            if let target, target > 0 {
                GrowBar(fraction: min(Double(value) / Double(target), 1), color: .doneMark)
                Text("of \(target.formatted())").plateFont(.note).foregroundStyle(.inkSecondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(target.map { String(localized: "\(value) of \($0)") } ?? value.formatted())
    }
}

// MARK: - Recent records

struct RecentRecordsCard: View {
    @Bindable var presenter: ProgressCarouselPresenter

    private var method: MethodInfo? {
        // Reps are a count; the other two are worked out.
        switch presenter.recordKind {
        case .oneRepMax: return .estimatedOneRepMax
        case .volume:    return .tonnage
        case .reps:      return nil
        }
    }

    var body: some View {
        let rows = presenter.recordRows
        WeekPart(title: String(localized: "Recent Records"), method: method) {
            if rows.isEmpty {
                SheetTitle(
                    title: String(localized: "No Records Yet"),
                    detail: String(localized: "Finish a workout and your best lifts appear here.")
                )
            }
            ForEach(rows) { row in
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    AdaptiveStack(spacing: Spacing.s) {
                        Text(verbatim: row.name).plateFont(.detailStrong).frame(maxWidth: .infinity, alignment: .leading)
                        Text(verbatim: row.valueText).plateFont(.figureMini)
                    }
                    GrowBar(fraction: row.fraction, color: .doneMark).accessibilityHidden(true)
                }
                .accessibilityElement(children: .combine)
            }
        } choice: {
            SegmentPills(options: ProgressCarouselMetrics.RecordKind.allCases, selection: $presenter.recordKind, title: \.title)
        }
    }
}
