//
//  WeekStoryPages.swift
//  Compound
//
//  What each chapter of the week's story shows.
//

import SwiftUI

// MARK: - Trained

struct WeekStoryTrained: View {
    let story: WeekStory
    let distanceUnit: DistanceUnitPreference

    /// As many bars as an iPhone has room for.
    private static let musclesShown = 7
    private static let barHeight: CGFloat = 80
    /// The bottom of the weekly band, under which a bar is pale.
    private static let enoughSets: Double = 10

    var body: some View {
        let review = story.review
        if story.isQuiet {
            StageTitle(title: String(localized: "A Quiet Week"), lines: quietLines, imageName: imageName)
        } else {
            StageTitle(title: title, lines: lines, imageName: imageName)
            Spacer(minLength: 0)
            if !review.setsPerMuscle.isEmpty { muscles }
        }
    }

    private var title: String {
        let review = story.review
        return review.sessionCount >= review.goal ? String(localized: "Every Workout") : String(localized: "Your Training")
    }

    private var imageName: String? {
        story.review.personalRecords.lazy.compactMap { Constants.exerciseImageName(for: $0.exerciseName) }.first
            ?? Constants.exerciseImageName(for: "Barbell Bench Press")
    }

    private var quietLines: [String] {
        story.review.sessionCount == 0
            ? [String(localized: "Nothing was logged. This week is a new one.")]
            : [String(localized: "1 workout, and it counts"), String(localized: "Food wasn't logged.")]
    }

    private var lines: [String] {
        let review = story.review
        var lines = [String(localized: "\(review.sessionCount) of \(review.goal) workouts")]
        if review.volumeKg > 0 {
            lines.append([review.volumeText, review.volumeChangeText].compactMap { $0 }.joined(separator: ", "))
        }
        if !review.personalRecords.isEmpty { lines.append(String(localized: "\(review.personalRecords.count) PRs")) }
        if let strava = review.strava {
            let distance = strava.distanceMeters > 0 ? Format.distance(meters: strava.distanceMeters, unit: distanceUnit) : nil
            lines.append([String(localized: "Strava: \(strava.count.formatted())"), distance].compactMap { $0 }.joined(separator: ", "))
        }
        return lines
    }

    private var muscles: some View {
        let shown = Array(story.review.setsPerMuscle.prefix(Self.musclesShown))
        let most = max(shown.first?.sets ?? 1, Self.enoughSets)
        return VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(spacing: Spacing.s) {
                Text("Sets per Muscle").plateFont(.detailStrong)
                MethodInfoButton(.weeklyHardSets, color: .inkSecondary)
            }
            HStack(alignment: .bottom, spacing: Spacing.s) {
                ForEach(Array(shown.enumerated()), id: \.element.muscle) { index, entry in
                    VStack(spacing: Spacing.xxs) {
                        Text(entry.sets, format: .number.precision(.fractionLength(0...1)))
                            .plateFont(.figureMini)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        RisingBar(
                            fraction: 1,
                            index: index,
                            color: entry.sets >= Self.enoughSets ? Color.Metric.muscleGroups : .muscleSoft,
                            radius: Radius.s
                        )
                        .frame(height: Self.barHeight * entry.sets / most)
                        // Two lines are kept for every name, so that the bars stand on one line.
                        Text(verbatim: " \n ")
                            .plateFont(.note)
                            .frame(maxWidth: .infinity)
                            .overlay(alignment: .top) {
                                // A word to a line, shrunk to fit and never broken.
                                VStack(spacing: 0) {
                                    ForEach(entry.muscle.name.split(separator: " ", maxSplits: 1), id: \.self) { word in
                                        Text(verbatim: String(word))
                                            .plateFont(.note)
                                            .foregroundStyle(.inkSecondary)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.6)
                                    }
                                }
                            }
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: entry.muscle.name))
                    .accessibilityValue(Text(verbatim: Format.sets(entry.sets)))
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
    }
}

// MARK: - Eaten

struct WeekStoryEaten: View {
    let presenter: WeekStoryPresenter
    let story: WeekStory

    private static let barHeight: CGFloat = 195

    var body: some View {
        if story.hasProteinTarget {
            StageFigure(
                value: story.enoughProteinDays.formatted(),
                label: story.enoughProteinDays == 1 ? String(localized: "day at your protein") : String(localized: "days at your protein"),
                method: .proteinTarget
            )
        } else {
            let logged = story.loggedDays.count
            StageFigure(value: logged.formatted(), label: logged == 1 ? String(localized: "day logged") : String(localized: "days logged"))
        }
        bars
        if let question = presenter.incompleteQuestion {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(spacing: Spacing.s) {
                    Text(verbatim: question).plateFont(.action)
                    MethodInfoButton(.checkInRules, color: .inkSecondary)
                }
                StageMessage(presenter.leftOutText)
            }
        } else if presenter.canMarkDays, !presenter.incompleteDays.isEmpty {
            StageMessage(presenter.leftOutText)
        }
        if let day = presenter.fastQuestionDay { fast(day) }
    }

    /// Protein against its target, or calories with no plan.
    private var bars: some View {
        let most = max(story.days.map(amount).max() ?? 0, 1)
        return HStack(alignment: .bottom, spacing: Spacing.s) {
            ForEach(Array(story.days.enumerated()), id: \.element.id) { index, day in
                VStack(spacing: Spacing.s) {
                    Button {
                        presenter.onDayPressed(day)
                    } label: {
                        bar(day, index: index, fraction: amount(day) / most)
                            .frame(height: Self.barHeight)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    // Not `.disabled`, which would dim it.
                    .allowsHitTesting(presenter.canMarkDays && day.isLogged)
                    .accessibilityLabel(Text(verbatim: day.weekday))
                    .accessibilityValue(Text(verbatim: spoken(day)))
                    .accessibilityAddTraits(presenter.incompleteDays.contains(day.dayKey) ? .isSelected : [])
                    Text(verbatim: day.letter)
                        .plateFont(.noteStrong)
                        .foregroundStyle(.inkSecondary)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .sensoryFeedback(.selection, trigger: presenter.incompleteDays)
    }

    @ViewBuilder
    private func bar(_ day: WeekStory.Day, index: Int, fraction: Double) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
        if !day.isLogged {
            shape.strokeBorder(.inkTertiary, style: StrokeStyle(lineWidth: PlateMetrics.ring, dash: [Spacing.xs, Spacing.xs]))
                .frame(height: Self.barHeight * 0.3)
                .frame(maxHeight: .infinity, alignment: .bottom)
        } else if presenter.incompleteDays.contains(day.dayKey) {
            // Left out: its outline, and nothing in it.
            shape.strokeBorder(.inkSecondary, lineWidth: PlateMetrics.ring)
                .frame(height: max(Self.barHeight * fraction, PlateMetrics.target))
                .frame(maxHeight: .infinity, alignment: .bottom)
        } else {
            let isEnough = day.hasEnoughProtein || !story.hasProteinTarget
            RisingBar(fraction: fraction, index: index, color: isEnough ? .protein : .inkTertiary, radius: Radius.s)
        }
    }

    private func amount(_ day: WeekStory.Day) -> Double {
        story.hasProteinTarget ? day.proteinGrams : day.intakeKcal ?? 0
    }

    private func spoken(_ day: WeekStory.Day) -> String {
        guard let intake = day.intakeKcal else { return String(localized: "Nothing logged") }
        return "\(Format.grams(day.proteinGrams)), \(Format.kcal(intake))"
    }

    private func fast(_ day: WeekStory.Day) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("Nothing logged on \(day.weekday). Did you fast?")
                .plateFont(.action)
            HStack(spacing: Spacing.s) {
                answer(String(localized: "I fasted"), String(localized: "Counts as 0 kcal"), day, isFast: true)
                answer(String(localized: "I didn't log"), String(localized: "\(day.weekday) is left out"), day, isFast: false)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func answer(_ title: String, _ detail: String, _ day: WeekStory.Day, isFast: Bool) -> some View {
        ChoicePlate(title: title, detail: detail, isOnStage: true, isPicked: presenter.fasts[day.dayKey] == isFast) {
            presenter.onFastAnswered(day, isFast: isFast)
        }
    }
}

// MARK: - Weight

struct WeekStoryWeight: View {
    @Bindable var presenter: WeekStoryPresenter
    let story: WeekStory

    private static let chartHeight: CGFloat = 220

    var body: some View {
        if presenter.asksForWeighIn {
            ask
        } else {
            StageFigure(value: figure, label: label, method: .weightTrend)
            if story.trend.count > 1 {
                TrendLine(
                    points: story.trend.map { TrendPoint(date: $0.date, value: presenter.inUnit($0.value)) },
                    color: Color.Metric.scaleWeight
                )
                .frame(height: Self.chartHeight)
                // The figure over it and the words under it say what it shows.
                .accessibilityHidden(true)
            }
            if let text = presenter.weightText { StageMessage(text) }
        }
    }

    private var unit: String { presenter.weightUnit.abbreviation }

    private var figure: String {
        if let change = story.review.weightChangeKg {
            return presenter.inUnit(change).formatted(.number.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false)))
        }
        return story.review.latestWeightKg.map { presenter.inUnit($0).formatted(.number.precision(.fractionLength(1))) } ?? Format.placeholder
    }

    private var label: String {
        story.review.weightChangeKg == nil ? unit : String(localized: "\(unit) this week")
    }

    private var ask: some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            StageTitle(title: String(localized: "Weigh In?"))
            StageMessage(presenter.weighInQuestion)
            HStack {
                step(Symbol.decrease, String(localized: "Less"), -1)
                Spacer()
                Figure(presenter.weight.formatted(.number.precision(.fractionLength(1))), unit: unit, font: .figureLarge)
                Spacer()
                step(Symbol.add, String(localized: "More"), 1)
            }
            Ruler(String(localized: "Weight"), value: $presenter.weight, scale: presenter.weightScale) { value in
                "\(value.formatted(.number.precision(.fractionLength(1)))) \(unit)"
            }
            .padding(.horizontal, -StageMetrics.padding)
        }
    }

    private func step(_ symbol: String, _ name: String, _ marks: Int) -> some View {
        Button(name, systemImage: symbol) {
            let scale = presenter.weightScale
            presenter.weight = scale.value(at: scale.mark(for: presenter.weight) + marks)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.plateRound)
        .buttonRepeatBehavior(.enabled)
    }
}

// MARK: - Together

struct WeekStoryTogether: View {
    let story: WeekStory

    private static let columnHeight: CGFloat = 72

    var body: some View {
        StageTitle(title: String(localized: "Side by Side"))
        VStack(alignment: .leading, spacing: Spacing.l) {
            columns(String(localized: "Trained"), color: Color.Metric.workouts, most: story.days.map(\.sets).max().map(Double.init) ?? 1) { day in
                (Double(day.sets), day.hasTrained)
            }
            columns(String(localized: "Protein"), color: .protein, most: story.days.map(\.proteinGrams).max() ?? 1) { day in
                (day.proteinGrams, day.hasEnoughProtein)
            }
            HStack(spacing: Spacing.s) {
                ForEach(story.days) { day in
                    Text(verbatim: day.letter)
                        .plateFont(.noteStrong)
                        .foregroundStyle(.inkSecondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
        .accessibilityHidden(true)
        Text(verbatim: story.comparison)
            .plateFont(.title)
            .foregroundStyle(.inkPrimary)
    }

    private func columns(
        _ title: String,
        color: Color,
        most: Double,
        value: @escaping (WeekStory.Day) -> (amount: Double, isOn: Bool)
    ) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(verbatim: title).plateFont(.detailStrong)
            HStack(alignment: .bottom, spacing: Spacing.s) {
                ForEach(Array(story.days.enumerated()), id: \.element.id) { index, day in
                    let shown = value(day)
                    // A sliver stands for nothing, so that every day has its place.
                    RisingBar(
                        fraction: max(shown.amount / max(most, 1), 0.08),
                        index: index,
                        color: shown.isOn ? color : .inkTertiary,
                        radius: Radius.s
                    )
                }
            }
            .frame(height: Self.columnHeight)
        }
    }
}

// MARK: - Target

struct WeekStoryTargetPage: View {
    let presenter: WeekStoryPresenter
    let story: WeekStory

    var body: some View {
        switch presenter.breakStage {
        case .asking:
            StageTitle(title: String(localized: "Take a Break"))
            StageMessage(String(localized: "Stop logging food for as long as you like. Your target waits, and your week still shows what you trained."))
        case .started:
            StageTitle(title: String(localized: "On a Break"))
            StageMessage(String(localized: "Your target is waiting at \(Format.kcal(calories)), and we won't ask about food."))
            badge
        case .none:
            decided
        }
    }

    private var calories: Double { presenter.currentTarget?.calories ?? 0 }

    @ViewBuilder
    private var decided: some View {
        switch presenter.target {
        case .change(let proposal):
            heading(String(localized: "This week"), .targetProposal)
            StageFigure(
                value: WeekStoryTarget.whole(proposal.proposedTargetKcal),
                label: String(localized: "kcal a day"),
                detail: WeekStoryTarget.reason(for: proposal)
            )
            if let new = presenter.proposedTarget, let old = presenter.currentTarget { meters(new, was: old) }
        case .overTarget(let note):
            heading(String(localized: "Your target stays"), .targetProposal)
            StageFigure(value: WeekStoryTarget.whole(note.targetKcal), label: String(localized: "kcal a day"))
            WeekBars(days: calorieBars, target: note.targetKcal, format: WeekStoryTarget.whole)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("You averaged \(WeekStoryTarget.whole(note.recentIntakeKcal)).").plateFont(.title)
                StageMessage(String(localized: "Getting closer to your target will do more than lowering it."))
            }
        case .learning:
            let days = presenter.learningDays
            let logged = days.filter { $0 }.count
            heading(String(localized: "Still learning"), .adaptiveExpenditure)
            StageFigure(value: logged.formatted(), label: logged == 1 ? String(localized: "day logged so far") : String(localized: "days logged so far"))
            squares(days)
            StageMessage(String(localized: "After about three weeks of logging food and weighing in, we can work out what you really burn and fit your target to it. Until then it stays at \(WeekStoryTarget.whole(calories))."))
        case .same:
            heading(String(localized: "Same again"), .targetProposal)
            StageFigure(value: WeekStoryTarget.whole(calories), label: String(localized: "kcal a day"), detail: presenter.sameText)
            if let target = presenter.currentTarget { meters(target, was: nil) }
        }
    }

    private func heading(_ title: String, _ method: MethodInfo) -> some View {
        HStack(spacing: Spacing.s) {
            Text(verbatim: title).plateFont(.action)
            Spacer()
            MethodInfoButton(method, color: .inkSecondary)
        }
        .padding(.bottom, -Spacing.m)
    }

    private func meters(_ new: DailyMacroTarget, was old: DailyMacroTarget?) -> some View {
        VStack(spacing: PlateMetrics.padding) {
            meter(String(localized: "Protein"), new.proteinGrams, old?.proteinGrams, .protein)
            meter(String(localized: "Carbs"), new.carbGrams, old?.carbGrams, .carbs)
            meter(String(localized: "Fat"), new.fatGrams, old?.fatGrams, .fat)
        }
    }

    private func meter(_ name: String, _ new: Double, _ old: Double?, _ color: Color) -> some View {
        StageMeter(
            name: name,
            value: old.map { WeekStoryTarget.macro(new, was: $0) } ?? Format.grams(new),
            fraction: new / max(new, old ?? 0, 1),
            color: color
        )
    }

    private var calorieBars: [WeekBar] {
        story.days.map { WeekBar(id: $0.date, letter: $0.letter, spoken: $0.weekday, amount: $0.intakeKcal ?? 0) }
    }

    private func squares(_ days: [Bool]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.s), count: 7), spacing: Spacing.s) {
            ForEach(Array(days.enumerated()), id: \.offset) { _, isLogged in
                let shape = RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
                if isLogged {
                    shape.fill(Color.doneMark)
                        .frame(height: PlateMetrics.target)
                        .overlay { Image(systemName: Symbol.selected).plateFont(.action).foregroundStyle(.onMetric) }
                } else {
                    shape.strokeBorder(.inkTertiary, style: StrokeStyle(lineWidth: PlateMetrics.ring, dash: [Spacing.xs, Spacing.xs]))
                        .frame(height: PlateMetrics.target)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private var badge: some View {
        Image(systemName: "cup.and.saucer.fill")
            .resizable()
            .scaledToFit()
            .foregroundStyle(.onMetric)
            .padding(StageMetrics.artTravel)
            .frame(width: StageMetrics.shortArt.width, height: StageMetrics.shortArt.width)
            .background(Color.Metric.exercises, in: .circle)
            .frame(maxWidth: .infinity)
            .padding(.top, Spacing.xl)
            .accessibilityHidden(true)
    }
}
