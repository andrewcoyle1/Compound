//
//  YourPlanPartView.swift
//  Compound
//

import SwiftUI

/// One part of the plan on a page of its own. Its changes show at once, and wait for the plan's Save.
struct YourPlanPartView: View {
    let part: YourPlanPart
    @State var presenter: YourPlanPresenter

    var body: some View {
        switch part {
        case .goal: YourPlanGoalView(presenter: presenter)
        case .split: YourPlanSplitView(presenter: presenter)
        case .days: YourPlanDaysView(presenter: presenter)
        case .rest: YourPlanBreakView(presenter: presenter)
        case .bigger: YourPlanBiggerDayView(presenter: presenter)
        case .own: YourPlanOwnView(presenter: presenter)
        }
    }
}

extension View {
    /// The canvas, the title and what is under it, for each part.
    func planPart(_ title: LocalizedStringKey, _ subtitle: String) -> some View {
        scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .foregroundStyle(.inkPrimary)
            .background(Color.canvas)
            .navigationTitle(title)
            .navigationSubtitle(Text(verbatim: subtitle))
            .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - The goal

struct YourPlanGoalView: View {
    @Bindable var presenter: YourPlanPresenter

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                SegmentPills(options: presenter.objectives, selection: $presenter.objective, title: \.planTitle)
                if presenter.draft.objective == .maintain {
                    staying
                } else if presenter.isWeightHidden {
                    hiddenPace
                } else {
                    target
                    if presenter.canPickDate {
                        SegmentPills(options: [false, true], selection: $presenter.isByDate) {
                            $0 ? String(localized: "By a Day") : String(localized: "How Fast")
                        }
                    }
                    if presenter.isByDate, presenter.canPickDate { byDate } else { rate }
                    if let first = presenter.firstStopKg { firstStop(first) }
                }
                if presenter.draft.objective != .maintain { when }
                if let limit = presenter.limit { warning(limit) }
                if let sum = presenter.draftSum { EatRow(kcal: sum.eatKcal) }
                if !presenter.objectives.contains(.loseWeight) { notOffered }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .planPart("Your Goal", subtitle)
        .toolbar {
            if presenter.canStartFresh {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Start Again from Today's Weight", systemImage: Symbol.finish) { presenter.onStartFreshPressed() }
                    } label: {
                        Image(systemName: Symbol.more)
                    }
                    .accessibilityLabel("More")
                }
            }
        }
        .footCard(phase: presenter.possibleRateKg == nil) { foot }
    }

    private var subtitle: String {
        guard let weightKg = presenter.weightKg, !presenter.isWeightHidden else { return "" }
        return String(localized: "you weigh \(presenter.weight(weightKg))")
    }

    private var target: some View {
        VStack(alignment: .leading, spacing: 0) {
            Figure(presenter.target.formatted(.number.precision(.fractionLength(0...1))), unit: presenter.unit.abbreviation, font: .figureHuge)
            Ruler(String(localized: "Target weight"), value: $presenter.target, scale: presenter.limits.targetScale(presenter.draft.objective), gap: 26) { value in
                "\(value.formatted(.number.precision(.fractionLength(0...1)))) \(presenter.unit.abbreviation)"
            }
            // Losing and gaining have marks of their own.
            .id(presenter.draft.objective)
        }
    }

    private var rate: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Figure(
                    presenter.rateFigure(presenter.rate),
                    unit: String(localized: "\(presenter.unit.abbreviation) a week", comment: "After a figure: 0.4 kg a week"),
                    font: .figureHuge
                )
                Spacer(minLength: Spacing.s)
                Text(verbatim: presenter.pace.title).plateFont(.detailStrong).foregroundStyle(.inkSecondary).fixedSize()
            }
            .accessibilityElement(children: .combine)
            Ruler(String(localized: "How fast"), value: $presenter.rate, scale: presenter.limits.rateScale(presenter.draft.objective), gap: 40) { value in
                "\(presenter.rateFigure(value)) \(presenter.unit.abbreviation)"
            }
            .id(presenter.draft.objective)
        }
    }

    private var byDate: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: presenter.arrival.map(presenter.day) ?? "").plateFont(.figureSmall)
            Text("That takes \(presenter.rateFigure(presenter.rate)) \(presenter.unit.abbreviation) a week.")
                .plateFont(.detail)
                .foregroundStyle(.inkSecondary)
            Ruler(
                String(localized: "The day"),
                value: $presenter.weeksAway,
                scale: presenter.weeksScale,
                gap: 26,
                label: { presenter.dayName(weeksAway: $0) },
                spoken: { presenter.dayName(weeksAway: $0) }
            )
            .id(presenter.draft.targetKg)
        }
    }

    private func firstStop(_ kilograms: Double) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            ProgressNote(
                symbol: Symbol.finish,
                title: String(localized: "A long way? \(presenter.weight(kilograms)) first"),
                detail: String(localized: "About 5% at a time. We ask at each stop if you want to go on, stay or rest.")
            )
            Button("Start with \(presenter.weight(kilograms))", systemImage: Symbol.finish) { presenter.onFirstStopPressed() }
                .buttonStyle(PlateCanvasStyle())
        }
    }

    /// The same two choices without a kilogram in sight.
    private var hiddenPace: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(spacing: Spacing.s) {
                ForEach([GoalLimits.Pace.gentle, .steady], id: \.self) { pace in
                    Button(pace.title.localizedCapitalized) { presenter.onPacePicked(pace) }
                        .buttonStyle(PickStyle(isPicked: presenter.pace == pace, isWide: true))
                }
            }
            ProgressNote(
                symbol: Symbol.hidden,
                title: String(localized: "Your weight isn't shown here"),
                detail: String(localized: "To pick a weight to aim for, show it again in Progress.")
            )
        }
    }

    private var staying: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            if let weightKg = presenter.weightKg, !presenter.isWeightHidden {
                Figure(
                    presenter.limits.inUnit(weightKg).formatted(.number.precision(.fractionLength(0...1))),
                    unit: presenter.unit.abbreviation,
                    font: .hero
                )
            }
            Text("You eat what you burn. If your weight drifts, we say so and suggest a small change.")
                .plateFont(.body)
                .foregroundStyle(.inkSecondary)
        }
        .padding(.vertical, Spacing.l)
    }

    private var when: some View {
        HStack(alignment: .top, spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: 0) {
                if let arrival = presenter.arrival {
                    Text("Around \(presenter.day(arrival))").plateFont(.title)
                    if let hoped = presenter.arrivalWithoutLimit, hoped != arrival {
                        Text("Not \(presenter.day(hoped))").plateFont(.detail).foregroundStyle(.inkSecondary)
                    } else {
                        Text("If you keep to it. We check every week.").plateFont(.detail).foregroundStyle(.inkSecondary)
                    }
                } else {
                    Text("No date to give").plateFont(.title)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            MethodInfoButton(.goalTimeline, color: .inkSecondary)
        }
    }

    private func warning(_ limit: YourPlanLimit) -> some View {
        ProgressNote(
            symbol: Symbol.warning,
            title: presenter.limitTitle(limit),
            detail: presenter.limitDetail(limit),
            method: .calorieFloor,
            isWarning: true
        )
    }

    private var notOffered: some View {
        ProgressNote(
            symbol: Symbol.health,
            title: String(localized: "Losing isn't offered"),
            detail: notOfferedDetail,
            method: .weightChangeRate
        )
    }

    private var notOfferedDetail: String {
        let help = String(localized: "If eating or your weight worries you, a doctor can help.")
        guard let lowest = presenter.limits.lowestHealthyKg, !presenter.isWeightHidden else { return help }
        let why = String(localized: "\(presenter.weight(lowest)) is where underweight ends for your height.")
        return "\(why) \(help)"
    }

    @ViewBuilder
    private var foot: some View {
        VStack(spacing: Spacing.m) {
            if let possible = presenter.possibleRateKg {
                Button("Done", systemImage: Symbol.selected) { dismiss() }.buttonStyle(.plateQuietWide)
                Button(makeIt(possible), systemImage: Symbol.selected) { presenter.onMakePossiblePressed() }.buttonStyle(.platePrimaryWide)
            } else {
                Button("Done", systemImage: Symbol.selected) { dismiss() }.buttonStyle(.platePrimaryWide)
            }
        }
    }

    private func makeIt(_ rateKg: Double) -> String {
        presenter.isWeightHidden
            ? String(localized: "Go Gentler")
            : String(localized: "Make It \(presenter.rateFigure(presenter.limits.inUnit(rateKg)))")
    }
}

extension OverarchingObjective {
    /// One word, for the row at the top of the goal.
    fileprivate var planTitle: String {
        switch self {
        case .loseWeight: return String(localized: "Lose")
        case .maintain: return String(localized: "Stay", comment: "A weight goal: stay at this weight")
        case .gainWeight: return String(localized: "Gain")
        }
    }
}

// MARK: - The split

struct YourPlanSplitView: View {
    @Bindable var presenter: YourPlanPresenter

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                if let sum = presenter.draftSum { MacroShare(day: sum.day, height: 120) }
                protein
                rest
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .planPart("How It's Split", presenter.draftSum.map { String(localized: "\($0.eatKcal.formatted()) kcal a day") } ?? "")
        .footCard {
            Button("Done", systemImage: Symbol.selected) { dismiss() }.buttonStyle(.platePrimaryWide)
        }
        .sheet(isPresented: $presenter.isWhyProteinShown) { WhyProteinSheet(presenter: presenter) }
    }

    private var protein: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Button { presenter.isWhyProteinShown = true } label: {
                HStack {
                    Text("Protein").plateFont(.plateTitle)
                    Spacer(minLength: Spacing.s)
                    Text("\(presenter.proteinPerKg.formatted(.number.precision(.fractionLength(0...1)))) g for each kg")
                        .plateFont(.detail)
                        .foregroundStyle(.inkSecondary)
                    Image(systemName: Symbol.info).plateFont(.detail).foregroundStyle(.inkSecondary)
                }
                .frame(minHeight: PlateMetrics.target)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows how it is worked out")
            PlateGrid(spacing: Spacing.xs, columns: 4) {
                ForEach(ProteinIntake.allCases) { protein in
                    Button(protein.shortTitle) { presenter.onProteinPicked(protein) }
                        .buttonStyle(PickStyle(isPicked: presenter.draft.protein == protein, isWide: true))
                }
            }
        }
    }

    private var rest: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack {
                Text("The rest").plateFont(.plateTitle)
                Spacer(minLength: 0)
                MethodInfoButton(.macroSplit, color: .inkSecondary)
            }
            PlateGrid {
                ForEach(PreferredDiet.allCases) { diet in
                    ChoicePlate(title: diet.shortTitle, detail: diet.shortDetail, isPicked: presenter.draft.diet == diet) {
                        presenter.onDietPicked(diet)
                    }
                }
            }
        }
    }
}

/// The protein as the sum it is, and which part of it is our own choice.
private struct WhyProteinSheet: View {
    let presenter: YourPlanPresenter

    @Environment(\.dismiss) private var dismiss

    private var perKg: String { presenter.proteinPerKg.formatted(.number.precision(.fractionLength(1))) }
    private var grams: String {
        (presenter.draftSum?.day.proteinGrams ?? 0).formatted(.number.precision(.fractionLength(0)))
    }

    var body: some View {
        SheetFrame(detents: [.large]) {
            Text("Why \(grams) g of protein?").plateFont(.title)
            if !presenter.isWeightHidden {
                VStack(alignment: .leading, spacing: 0) {
                    Figure(perKg, unit: String(localized: "g for each kg"), font: .figureHuge)
                    Figure("× \(presenter.proteinWeightKg.formatted(.number.precision(.fractionLength(0...1))))", unit: "kg", font: .figureHuge)
                    Capsule().fill(.tint).frame(height: Spacing.xs).padding(.vertical, Spacing.s).accessibilityHidden(true)
                    Figure(grams, unit: String(localized: "g a day"), font: .figureHuge)
                }
            }
            ProgressNote(
                title: String(localized: "Most people level off at about 1.6 g"),
                detail: String(localized: "Anything over that is a margin for people who train hard. How much to add is our choice, not a finding."),
                method: .proteinTarget
            )
            if presenter.isProteinOnLessWeight {
                ProgressNote(
                    title: String(localized: "Not on all of your weight"),
                    detail: String(localized: "Over a BMI of 30, your whole weight would ask for more protein than you need.")
                )
            }
        }
        .footAction(String(localized: "Got It"), symbol: Symbol.selected) { dismiss() }
    }
}

// MARK: - The days

struct YourPlanDaysView: View {
    @Bindable var presenter: YourPlanPresenter

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                SegmentPills(options: CalorieDistribution.allCases, selection: $presenter.distribution) { distribution in
                    distribution == .even ? String(localized: "Every Day the Same") : String(localized: "Training Days")
                }
                if let days = presenter.drafted?.days {
                    PlanWeekBars(days: days, high: presenter.highDays, onDay: presenter.onDayPressed)
                        .disabled(presenter.draft.distribution == .even)
                }
                if presenter.draft.distribution == .varied {
                    ProgressNote(
                        title: String(localized: "Train on another day? Move the bigger one"),
                        detail: String(localized: "Tap a day to give it more, or to take it back."),
                        method: .calorieCycling
                    )
                } else {
                    ProgressNote(
                        title: String(localized: "The same every day"),
                        detail: String(localized: "The easiest to keep to. Pick Training Days to eat more when you train."),
                        method: .calorieCycling
                    )
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .planPart("Your Week", String(localized: "the week adds up the same"))
        .footCard {
            Button("Done", systemImage: Symbol.selected) { dismiss() }.buttonStyle(.platePrimaryWide)
        }
    }
}
