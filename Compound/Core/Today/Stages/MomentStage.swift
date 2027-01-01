//
//  MomentStage.swift
//  Compound
//
//  The picked moment, filling the stage. A moment that is done has only a quiet button; the black one is
//  what to do next.
//

import SwiftUI

struct MomentStage<WorkoutStage: View>: View {
    let presenter: TodayPresenter
    let moment: TodayMoment
    @ViewBuilder let workoutStage: (TodaysWorkoutCardDelegate) -> WorkoutStage

    var body: some View {
        switch moment.kind {
        case .setUp: SetUpStage(presenter: presenter)
        case .checkIn: checkIn
        case .weighIn: weighIn
        case .workout, .rest:
            workoutStage(TodaysWorkoutCardDelegate(
                session: moment.kind == .workout && moment.isDone ? presenter.sessionFinishedToday : nil,
                isDayComplete: presenter.checklist.isComplete,
                onNotToday: presenter.greetsBack ? { presenter.onNotTodayPressed() } : nil,
                onPutOff: { presenter.goOnFromWorkout() }
            ))
        case .meals(let meals): logged(meals)
        case .nextMeal(let meal, let isLast): food(next: meal, isLast: isLast)
        case .program: program
        case .loggingBreak: loggingBreak
        case .health: health
        case .steps: steps
        }
    }

    // MARK: - The week

    private var checkIn: some View {
        Stage {
            StageTitle(title: String(localized: "Your Week"))
                .frame(maxWidth: StageMetrics.beside, alignment: .leading)
                .frame(maxWidth: .infinity, minHeight: StageMetrics.art.height, alignment: .topLeading)
                .background(alignment: .topTrailing) {
                    WeekFan(content: presenter.weekFan)
                        .offset(x: StageMetrics.padding)
                }
            StageMessage(String(localized: "What you trained, ate and weighed. Then set this week’s calories."))
        } actions: {
            Button("Play", systemImage: Symbol.start) { presenter.onStartCheckInPressed() }
                .buttonStyle(.platePrimaryStage)
            Button("Skip") { presenter.onSkipCheckInPressed() }
                .buttonStyle(.plateQuietStage)
                .accessibilityLabel("Skip This Week")
        }
    }

    // MARK: - Weigh-in

    private var weighIn: some View {
        let content = presenter.weighInStage
        return Stage {
            if let figure = content.figure {
                StageFigure(value: figure, label: content.label, detail: content.change)
                if content.points.count > 1 {
                    TrendLine(points: content.points, color: Color.Metric.scaleWeight)
                        .frame(height: StageMetrics.chart)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Weigh-ins over the last 30 days")
                }
            } else {
                StageTitle(title: String(localized: "Weigh In"))
                StageMessage(String(localized: "Your trend starts with the first one."))
            }
        } actions: {
            if !content.isToday {
                Button("Log Weight", systemImage: Symbol.add) { presenter.onLogWeightPressed() }
                    .buttonStyle(.platePrimaryStage)
            }
            if content.isToday {
                Button("See the Trend") { presenter.onWeighInPressed() }
                    .buttonStyle(.plateQuietWide)
            } else if content.figure != nil {
                Button("Trend") { presenter.onWeighInPressed() }
                    .buttonStyle(.plateQuietStage)
                    .accessibilityLabel("See the Trend")
            }
        }
    }

    // MARK: - Food

    private func logged(_ meals: [MealLogModel]) -> some View {
        let content = presenter.mealsStage(meals)
        return Stage {
            StageFigure(value: content.figure, label: content.label)
            StageRows(rows: content.rows)
        } actions: {
            if let meal = content.meal {
                Button("See the Meal") { presenter.onSeeMealPressed(meal) }
                    .buttonStyle(.plateQuietWide)
            } else {
                Button("See Today's Food") { presenter.onSeeFoodPressed() }
                    .buttonStyle(.plateQuietWide)
            }
        }
    }

    private func food(next meal: MealName?, isLast: Bool) -> some View {
        let content = presenter.foodStage(next: meal, isLast: isLast)
        return Stage {
            StageFigure(
                value: content.figure,
                label: content.label,
                method: content.macros == nil ? nil : .calorieAdherenceBand,
                detail: content.detail
            )
            if let macros = content.macros {
                VStack(spacing: PlateMetrics.padding) {
                    meter(String(localized: "Protein"), macros.eaten.proteinGrams, macros.target.proteinGrams, .protein)
                    meter(String(localized: "Carbs"), macros.eaten.carbGrams, macros.target.carbGrams, .carbs)
                    meter(String(localized: "Fat"), macros.eaten.fatGrams, macros.target.fatGrams, .fat)
                }
            }
        } actions: {
            Button("Log Meal", systemImage: Symbol.add) { presenter.onLogMealPressed() }
                .buttonStyle(.platePrimaryStage)
        }
    }

    private func meter(_ name: String, _ eaten: Double, _ target: Double, _ color: Color) -> some View {
        StageMeter(
            name: name,
            value: "\(eaten.formatted(.number.precision(.fractionLength(0)))) / \(Format.grams(target))",
            fraction: target > 0 ? min(1, eaten / target) : 0,
            color: color
        )
    }

    // MARK: - No workout to do

    @ViewBuilder
    private var program: some View {
        if let workout = presenter.workoutUnderWay {
            Stage {
                StageTitle(title: workout)
                StageMessage(String(localized: "Your workout is still going."))
            } actions: {
                Button("Resume Workout", systemImage: Symbol.start) { presenter.onResumeWorkoutPressed() }
                    .buttonStyle(.platePrimaryStage)
            }
        } else if let ended = presenter.endedBlock {
            Stage {
                StageTitle(title: String(localized: "\(ended.isPlanDone ? ended.macrocycle.name : ended.block.name) is done"))
                LoadedBar(plates: LoadedBar.Plate.plates(of: ended.block))
                StageMessage(String(localized: "\(BlockWords.workouts(ended.block)). What comes next waits until you pick it."))
            } actions: {
                VStack(spacing: Spacing.s) {
                    Button("See What's Next", systemImage: Symbol.nextField) { presenter.onEndedBlockPressed() }
                        .buttonStyle(.platePrimaryStage)
                    Button("Just Train Today") { presenter.onStartEmptyWorkoutPressed() }
                        .buttonStyle(.plateQuietWide)
                }
            }
        } else if presenter.hasActiveMesocycle {
            Stage {
                StageTitle(title: String(localized: "Nothing Scheduled"))
                StageMessage(String(localized: "Start an empty workout and add exercises as you go."))
            } actions: {
                Button("Start Empty Workout", systemImage: Symbol.start) { presenter.onStartEmptyWorkoutPressed() }
                    .buttonStyle(.platePrimaryStage)
            }
        } else {
            Stage {
                StageTitle(
                    title: String(localized: "Start Training"),
                    imageName: Constants.exerciseImageName(for: "Barbell Bench Press"),
                    isShort: true
                )
                StageMessage(String(localized: "A mesocycle is a block of training, usually a few weeks, that repeats the same days. Choose one to follow."))
            } actions: {
                VStack(spacing: Spacing.s) {
                    Button("Choose Mesocycle") { presenter.onChooseMesocyclePressed() }
                        .buttonStyle(.platePrimaryStage)
                    Button("Start Empty Workout") { presenter.onStartEmptyWorkoutPressed() }
                        .buttonStyle(.plateQuietWide)
                }
            }
        }
    }

    // MARK: - The break and Apple Health

    private var loggingBreak: some View {
        Stage {
            StageTitle(title: String(localized: "On a Break"))
            StageMessage(String(localized: "Your expenditure estimate is frozen while the break is open."))
        } actions: {
            Button("End My Break") { presenter.onEndBreakPressed() }
                .buttonStyle(.platePrimaryStage)
        }
    }

    private var health: some View {
        Stage {
            StageTitle(title: String(localized: "Count Your Steps"))
            StageMessage(String(localized: "Connect Apple Health and your steps show up here on their own."))
        } actions: {
            Button("Connect Apple Health") { presenter.onStarterStepPressed(.appleHealth) }
                .buttonStyle(.platePrimaryStage)
            Button("Hide") { presenter.onStarterDismissed() }
                .buttonStyle(.plateQuietStage)
        }
    }

    // MARK: - Steps

    private var steps: some View {
        let today = presenter.stepsToday
        let goal = presenter.stepGoal
        let isReached = today >= goal
        return Stage {
            StageFigure(
                value: today.formatted(),
                label: isReached ? String(localized: "steps. Goal reached.") : String(localized: "steps so far")
            )
            StageMeter(
                name: isReached ? String(localized: "Steps") : String(localized: "\((goal - today).formatted()) to go"),
                value: goal.formatted(),
                fraction: goal > 0 ? min(1, Double(today) / Double(goal)) : 0,
                color: Color.Metric.steps
            )
            HStack(spacing: Spacing.s) {
                Menu {
                    Picker("Step Goal", selection: Binding(get: { goal }, set: { presenter.onStepGoalSelected($0) })) {
                        ForEach(Set(TodayPresenter.stepGoalChoices + [goal]).sorted(), id: \.self) { choice in
                            Text("\(choice.formatted()) steps").tag(choice)
                        }
                    }
                } label: {
                    HStack(spacing: Spacing.xs) {
                        Text("Step goal: \(goal.formatted()) a day")
                        Image(systemName: Symbol.choose)
                            .accessibilityHidden(true)
                    }
                    .plateFont(.detail)
                    .foregroundStyle(.inkSecondary)
                    .frame(minHeight: PlateMetrics.target)
                }
                MethodInfoButton(.dailyStepGoal, color: .inkSecondary)
            }
        } actions: {
            Button("See Your Steps") { presenter.onSeeStepsPressed() }
                .buttonStyle(.plateQuietWide)
        }
    }
}
