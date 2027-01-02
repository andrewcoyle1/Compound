//
//  ExerciseModelDetailView.swift
//  Compound
//
//  Created by Andrew Coyle on 23/09/2025.
//

import SwiftUI

/// An exercise: how it has moved, the last times it was done, and what to aim for next.
struct ExerciseModelDetailView: View {

    @State var presenter: ExerciseModelDetailPresenter

    var delegate: ExerciseModelDetailDelegate

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var exercise: ExerciseModel { presenter.current(delegate.exerciseModel) }

    var body: some View {
        PlanPage(title: "", subtitle: "") {
            StageTitle(
                title: exercise.name,
                lines: [presenter.muscles(of: exercise)].filter { !$0.isEmpty },
                imageName: Constants.exerciseImageName(for: exercise),
                focus: MuscleFocus(exercise),
                isMoving: true
            )
            if !presenter.gaps(of: exercise).isEmpty { blanks }
            if presenter.stats.isEmpty {
                notDoneYet
            } else {
                trend.settles(0)
                records.settles(1)
                lastTimes
            }
            about
        }
        .toolbar { toolbarContent }
        .footCard(foldsBesideTab: true) { foot }
        .task { await presenter.onNextTask(exercise: exercise) }
        .task(id: exercise) { presenter.findFillSource(for: exercise) }
        .onAppear { presenter.onViewAppear(delegate: delegate) }
        .onDisappear { presenter.onViewDisappear(delegate: delegate) }
    }

    /// What it doesn't say yet, from the library where the name fits, else by hand.
    @ViewBuilder
    private var blanks: some View {
        if let source = presenter.fillSource {
            Button {
                Task { await presenter.fill(exercise, from: source) }
            } label: {
                ProgressNote(
                    symbol: Symbol.library,
                    title: String(localized: "Fill In from \(source.name)"),
                    detail: String(localized: "Adds what is blank here. Its name and your sets stay as they are.")
                )
            }
            .buttonStyle(.platePress)
            .accessibilityIdentifier("ExerciseDetail.fill")
            Button("Add It Yourself", systemImage: Symbol.edit) { presenter.onEditPressed(exercise: exercise) }
                .buttonStyle(PlateCanvasStyle())
        } else {
            Button { presenter.onEditPressed(exercise: exercise) } label: {
                ProgressNote(
                    symbol: Symbol.add,
                    title: presenter.gaps(of: exercise).title,
                    detail: String(localized: "Its sets then count for its muscles, and your gym’s weights fit it.")
                )
            }
            .buttonStyle(.platePress)
        }
    }

    private var notDoneYet: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("Not Done Yet").plateFont(.title).accessibilityAddTraits(.isHeader)
            Text("Log it in a workout, and its figures and last times show here.").plateFont(.detail).foregroundStyle(.inkSecondary)
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }

    // MARK: - How it has moved

    @ViewBuilder
    private var trend: some View {
        if let trend = presenter.trend {
            let unit = trend.isWeighted ? presenter.weightUnit.abbreviation : String(localized: "reps")
            let change = trend.change(unit: unit)
            TrendPlate(
                title: trend.isWeighted ? String(localized: "Estimated one-rep max") : String(localized: "Reps each time"),
                points: trend.points,
                unit: unit,
                color: .doneMark,
                change: change?.figure,
                changeDetail: change?.detail,
                method: trend.isWeighted ? .estimatedOneRepMax : nil,
                leastSpan: 5,
                format: { $0.formatted(.number.precision(.fractionLength(0...(trend.isWeighted ? 1 : 0)))) }
            )
        }
    }

    private var records: some View {
        PlateGrid {
            if presenter.stats.heaviestSetKg > 0, let date = presenter.stats.heaviestSetDate {
                fact(
                    String(localized: "Heaviest set"),
                    "\(presenter.formattedWeight(presenter.stats.heaviestSetKg)) × \(presenter.stats.repsAtHeaviestSet)",
                    date.formatted(.dateTime.month(.abbreviated).day().year())
                )
            }
            fact(
                String(localized: "In all"),
                Format.sets(Double(presenter.stats.totalSets)),
                presenter.stats.totalVolumeKg > 0
                    ? String(localized: "\(presenter.formattedWeight(presenter.stats.totalVolumeKg)) lifted")
                    : Format.reps(presenter.stats.totalReps),
                method: presenter.stats.totalVolumeKg > 0 ? .tonnage : nil
            )
        }
    }

    private func fact(_ title: String, _ figure: String, _ detail: String, method: MethodInfo? = nil) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            HStack(spacing: Spacing.xs) {
                Text(verbatim: title).plateFont(.detailStrong).foregroundStyle(.inkSecondary)
                if let method { MethodInfoButton(method, color: .inkSecondary) }
            }
            Text(verbatim: figure).plateFont(.figure).minimumScaleFactor(0.7).lineLimit(1)
            Text(verbatim: detail).plateFont(.note).foregroundStyle(.inkSecondary)
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .plateSurface()
    }

    // MARK: - Last times

    @ViewBuilder
    private var lastTimes: some View {
        let records = presenter.recordSessionIds
        HStack(alignment: .firstTextBaseline) {
            Text("Last Times").plateFont(.title).accessibilityAddTraits(.isHeader)
            Spacer()
            Text("\(presenter.stats.performances.count) in all").plateFont(.detail).foregroundStyle(.inkSecondary)
        }
        .padding(.top, Spacing.s)
        PlateGrid {
            ForEach(presenter.times) { time in
                self.time(time, isRecord: records.contains(time.sessionId))
            }
        }
        if presenter.hasMoreTimes {
            Button("Show All") {
                withReducedMotionAnimation(.plate) { presenter.showsAllTimes = true }
            }
            .buttonStyle(.plateQuietWide)
        }
    }

    private func time(_ time: ExerciseModelDetailStats.Performance, isRecord: Bool) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack {
                Text(time.date, format: .dateTime.month(.abbreviated).day()).plateFont(.detailStrong)
                Spacer()
                if isRecord {
                    Image(systemName: Symbol.personalRecord).plateFont(.detailStrong).accessibilityLabel("Your best until then")
                }
            }
            ForEach(Array(time.sets.enumerated()), id: \.element.id) { index, set in
                Text(verbatim: presenter.setLine(set, mode: time.trackingMode))
                    .plateFont(.plateTitle)
                    .foregroundStyle(index == 0 ? .inkPrimary : .inkSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .plateSurface()
        .accessibilityElement(children: .combine)
    }

    // MARK: - What it is

    private var about: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("About").plateFont(.title).accessibilityAddTraits(.isHeader)
            if let description = exercise.description, !description.isEmpty {
                Text(verbatim: description).plateFont(.detail)
            }
            if let equipment = presenter.equipment(of: exercise) {
                line(String(localized: "Equipment"), equipment)
            }
            if let type = exercise.type {
                line(String(localized: "Type"), type.name)
            }
            if let laterality = exercise.laterality {
                line(String(localized: "Sides"), laterality.name)
            }
            if exercise.bodyWeightContribution > 0 {
                line(String(localized: "Of your body weight"), Format.percent(Double(exercise.bodyWeightContribution) / 100))
            }
            // Nothing is rated 0: that is one nobody has rated.
            if exercise.rangeOfMotion > 0 {
                line(String(localized: "Range of motion"), String(localized: "\(exercise.rangeOfMotion) of 5"))
            }
            if exercise.stability > 0 {
                line(String(localized: "Stability"), String(localized: "\(exercise.stability) of 5"))
            }
            if !exercise.alternateNames.isEmpty {
                line(String(localized: "Also called"), exercise.alternateNames.formatted(.list(type: .or)))
            }
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }

    private func line(_ title: String, _ value: String) -> some View {
        let isStacked = dynamicTypeSize.isAccessibilitySize
        return AdaptiveStack(verticalAlignment: .firstTextBaseline, spacing: isStacked ? Spacing.xxs : Spacing.m) {
            Text(verbatim: title).plateFont(.detail).foregroundStyle(.inkSecondary)
            Text(verbatim: value)
                .plateFont(.detailStrong)
                .frame(maxWidth: .infinity, alignment: isStacked ? .leading : .trailing)
                .multilineTextAlignment(isStacked ? .leading : .trailing)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - The foot

    @ViewBuilder
    private var foot: some View {
        if let next = presenter.next, let figure = next.figure, let workout = presenter.nextWorkout {
            FootFigure(
                figure: figure,
                detail: next.change.map { String(localized: "to aim for next, \($0)") } ?? String(localized: "to aim for next"),
                standsAlone: true,
                method: workout.lightDay?.method ?? .smartProgression
            ) {
                Button("See Workout") { presenter.onNextWorkoutPressed() }
                    .buttonStyle(.plateQuiet)
                    .accessibilityHint(Text(verbatim: workout.workoutTemplate.name))
            }
        } else {
            FootFigure(
                figure: presenter.stats.isEmpty ? String(localized: "Not yet") : String(localized: "\(presenter.stats.performances.count) times"),
                detail: String(localized: "not in a workout to come")
            ) { }
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        AskCoachToolbarItem { presenter.onAskCoachPressed(exercise: delegate.exerciseModel) }
        if presenter.canDelete(exercise: delegate.exerciseModel) {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if presenter.canEdit(exercise) {
                        Button("Edit Exercise", systemImage: Symbol.edit) { presenter.onEditPressed(exercise: exercise) }
                        Button("Change Muscles", systemImage: Symbol.muscleGroup) { presenter.onMusclesPressed(exercise: exercise) }
                    }
                    Button(role: .destructive) {
                        presenter.showDeleteConfirmation(exercise: delegate.exerciseModel)
                    } label: {
                        Label("Delete Exercise", systemImage: Symbol.delete)
                    }
                } label: {
                    Image(systemName: Symbol.more)
                }
                .disabled(presenter.isDeleting)
                .accessibilityLabel("Exercise options")
            }
        }
    }
}

extension CoreBuilder {
    func exerciseModelDetailView(router: AnyRouter, delegate: ExerciseModelDetailDelegate) -> some View {
        ExerciseModelDetailView(
            presenter: ExerciseModelDetailPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self)),
            delegate: delegate
        )
    }
}

extension CoreRouter {
    /// Browsing, so a push wherever it is opened from (Profile's exercise list, a workout
    /// template, a tracked exercise's settings); the system Back button replaces its Close button.
    func showExerciseModelDetailView(delegate: ExerciseModelDetailDelegate) {
        router.showScreen(.push) { router in
            builder.exerciseModelDetailView(router: router, delegate: delegate)
        }
    }
}

#Preview("About Section") {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    RouterView { router in
        builder.exerciseModelDetailView(
            router: router,
            delegate: ExerciseModelDetailDelegate(
                exerciseModel: ExerciseModel.mocks[0]
            )
        )
    }
    
}
