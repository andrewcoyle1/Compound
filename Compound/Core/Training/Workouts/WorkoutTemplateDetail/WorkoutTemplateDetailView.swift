//
//  WorkoutTemplateDetailView.swift
//  Compound
//
//  Created by Andrew Coyle on 23/09/2025.
//

import SwiftUI

struct WorkoutTemplateDetailDelegate {
    let workoutTemplate: WorkoutTemplateModel
    let mesocycleId: String?
    let onStartWorkoutPressed: (@Sendable () -> Void)?
    /// Why this one is lighter than planned. Nil when it isn't.
    var lightDay: LightDay?
    /// The 1-based microcycle the day was opened from, whose targets the screen shows and Start
    /// uses; nil for a template on its own.
    var microcycleIndex: Int?
    var periodisationPhase: PeriodisationPhase?
    /// False for a preview of a later microcycle's day, which is not started from there.
    var allowsStart: Bool = true
    /// The mesocycle this workout is a day of, when the library opens one to start on its own
    /// (so `mesocycleId` is nil). Opened from the mesocycle itself, `mesocycleId` says the same.
    var mesocycle: Mesocycle?

    var isDeloadCycle: Bool { lightDay != nil }
    /// Lighter for today alone, which can be undone.
    var isLighterToday: Bool { lightDay?.isForOneDay == true && allowsStart }
}

struct WorkoutTemplateDetailView: View {

    @State var presenter: WorkoutTemplateDetailPresenter
    
    let delegate: WorkoutTemplateDetailDelegate

    private var isAuthor: Bool {
        presenter.currentUser?.userId == delegate.workoutTemplate.authorId
    }

    private var owningMesocycle: Mesocycle? {
        presenter.owningMesocycle(delegate: delegate)
    }
    
    var body: some View {
        let workout = presenter.planned(delegate)
        PlanPage(title: delegate.isLighterToday ? String(localized: "\(workout.name), lighter") : workout.name, subtitle: "") {
            // On the page, where a long one has room.
            if let about = workout.description, !about.isEmpty {
                Text(verbatim: about).plateFont(.detail).foregroundStyle(.inkSecondary)
            }
            if let about = presenter.lighterCut?.text {
                Text(verbatim: about).plateFont(.body).foregroundStyle(.inkSecondary)
            }
            summary(workout)
            PlateGrid {
                ForEach(Array(workout.exercises.enumerated()), id: \.element.id) { place, exercise in
                    plate(exercise, at: place).settles(place + 1)
                }
            }
            if delegate.isLighterToday { lighter(workout.name) }
            if delegate.allowsStart {
                place
                repairs
            }
            planNotes
        }
        .toolbar { toolbarContent }
        .footCard(foldsBesideTab: true) { foot }
        .task(id: presenter.gym(delegate)?.id) { await presenter.onTargetsTask(delegate: delegate) }
        .onAppear { presenter.onViewAppear(delegate: delegate) }
        .onDisappear { presenter.onViewDisappear(delegate: delegate) }
    }

    // MARK: - What it comes to

    private func summary(_ workout: WorkoutTemplateModel) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(alignment: .top) {
                HeadlineFigure(
                    value: workout.plannedSets.formatted(),
                    unit: presenter.unitText(workout)
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                MethodInfoButton(.plannedSetsPerMuscle, color: .inkSecondary)
            }
            MuscleSplit(muscles: WorkoutMuscle.top(of: workout))
            MuscleMap(shades: WorkoutMuscle.shades(of: workout))
                .frame(maxWidth: 240)
                .frame(maxWidth: .infinity)
        }
        .padding(Spacing.l)
        .plateSurface()
        .settles(0)
    }

    /// What a lighter day leaves alone, and the way back to all of it.
    @ViewBuilder
    private func lighter(_ name: String) -> some View {
        ProgressNote(
            symbol: Symbol.lighter,
            title: delegate.lightDay == .plan
                ? String(localized: "Your training plan has a light lift today") : String(localized: "Your next \(name) is the full one"),
            detail: delegate.lightDay == .plan
                ? String(localized: "It doesn't lower your next weights.") : String(localized: "Today never lowers a weight or counts as a miss."),
            method: .lighterDay
        )
        Button("Do All of It") { presenter.onDoAllOfItPressed(delegate: delegate) }
            .buttonStyle(.plateQuietWide)
    }

    /// The gym today's workout is at, with the way to another.
    private var place: some View {
        let gym = presenter.gym(delegate)
        return Menu {
            ForEach(presenter.gyms) { other in
                Button(other.name, systemImage: other.id == gym?.id ? Symbol.selected : Symbol.gym) { presenter.onGymPicked(other) }
            }
            Button("Somewhere New", systemImage: Symbol.add) { presenter.onNewPlacePressed(delegate) }
        } label: {
            HStack(spacing: Spacing.m) {
                Image(systemName: Symbol.gym).plateFont(.title).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(verbatim: gym?.name ?? String(localized: "Where are you training?")).plateFont(.plateTitle)
                    Text(verbatim: presenter.gymDetail(delegate)).plateFont(.detail).foregroundStyle(.inkSecondary)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(Spacing.l)
            .plateSurface()
        }
        .buttonStyle(.platePress)
    }

    /// What is out of order there, one tap from being back.
    private var repairs: some View {
        ForEach(presenter.repairs(delegate)) { repair in
            ChoiceRow(
                title: repair.isAsking ? String(localized: "Is \(repair.name) back?") : String(localized: "\(repair.name) is out of order"),
                detail: String(localized: "since \(repair.since.formatted(.dateTime.month(.abbreviated).day())), tap when it works again"),
                symbol: Symbol.warning,
                isPicked: false
            ) { presenter.onRepairedPressed(repair) }
        }
    }

    private func plate(_ exercise: WorkoutTemplateExercise, at place: Int) -> some View {
        Button { presenter.onExercisePressed(exercise.exercise) } label: {
            ArtPlate(
                title: exercise.exercise.name,
                figure: presenter.target(at: place)?.figure,
                detail: presenter.detail(of: exercise, at: place),
                imageName: Constants.exerciseImageName(for: exercise.exercise),
                focus: MuscleFocus(exercise.exercise)
            )
        }
        .buttonStyle(.platePress)
        .accessibilityHint("Opens the exercise")
    }

    /// What the plan's author wrote, for the exercises that have any of it.
    @ViewBuilder
    private var planNotes: some View {
        let supersets = presenter.supersetLabels(in: delegate.workoutTemplate.exercises)
        ForEach(delegate.workoutTemplate.exercises) { exercise in
            let lines = presenter.planLines(for: exercise, supersets: supersets)
            if !lines.isEmpty || exercise.planLink != nil {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(verbatim: exercise.exercise.name).plateFont(.plateTitle)
                    ForEach(lines, id: \.self) { line in
                        Text(verbatim: line).plateFont(.detail).foregroundStyle(.inkSecondary)
                    }
                    if let link = exercise.planLink {
                        Link(destination: link) { Label("Watch", systemImage: Symbol.openExternally).plateFont(.detailStrong) }
                            .frame(minHeight: PlateMetrics.target)
                            .accessibilityLabel(Text("Watch \(exercise.exercise.name)"))
                    }
                }
                .padding(PlateMetrics.padding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .plateSurface()
            }
        }
    }

    // MARK: - The foot

    private var foot: some View {
        FootFigure(
            figure: presenter.lengthText(delegate),
            detail: delegate.microcycleIndex.map { delegate.lightDay == .easyRound ? String(localized: "easy round \($0)") : String(localized: "round \($0)") }
                ?? String(localized: "about how long it takes"),
            standsAlone: true,
            method: delegate.lightDay?.method ?? .workoutLength
        ) {
            if let mesocycle = owningMesocycle {
                Button("Edit Plan", systemImage: Symbol.edit) { presenter.onEditMesocyclePressed(mesocycle) }
                    .buttonStyle(.plateRound)
                    .leftOutWhenFolded()
            } else if isAuthor {
                Button("Edit Workout", systemImage: Symbol.edit) { presenter.onEditWorkoutPressed(template: delegate.workoutTemplate) }
                    .buttonStyle(.plateRound)
                    .leftOutWhenFolded()
            }
            if delegate.allowsStart {
                Button("Start") {
                    presenter.onStartWorkoutPressed(
                        onStartWorkout: delegate.onStartWorkoutPressed,
                        workoutTemplate: delegate.workoutTemplate,
                        mesocycleId: delegate.mesocycleId,
                        microcycleIndex: delegate.microcycleIndex,
                        isDeloadCycle: delegate.isDeloadCycle
                    )
                }
                .buttonStyle(.platePrimary)
                .accessibilityLabel("Start Workout")
                .disabled(presenter.isStarting)
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if let mesocycle = owningMesocycle {
            // A day lives in its mesocycle, not the library: it is changed there, and kept apart
            // from it only as a copy the user asks for.
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        presenter.onEditMesocyclePressed(mesocycle)
                    } label: {
                        Label("Edit Block", systemImage: Symbol.edit)
                    }
                    Button {
                        presenter.onSaveCopyPressed(template: delegate.workoutTemplate)
                    } label: {
                        Label("Save a Copy to Workouts", systemImage: Symbol.add)
                    }
                    Button {
                        presenter.onSharePressed(template: delegate.workoutTemplate)
                    } label: {
                        Label("Share with Friends", systemImage: Symbol.share)
                    }
                } label: {
                    Image(systemName: Symbol.more)
                }
                .accessibilityLabel("Workout options")
            }
        } else if isAuthor {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        presenter.onEditWorkoutPressed(template: delegate.workoutTemplate)
                    } label: {
                        Label("Edit Workout", systemImage: Symbol.edit)
                    }
                    Button {
                        presenter.onSharePressed(template: delegate.workoutTemplate)
                    } label: {
                        Label("Share with Friends", systemImage: Symbol.share)
                    }
                    Button(role: .destructive) {
                        presenter.showDeleteConfirmation(workoutTemplate: delegate.workoutTemplate)
                    } label: {
                        Label("Delete Workout", systemImage: Symbol.delete)
                    }
                } label: {
                    Image(systemName: Symbol.more)
                }
                .disabled(presenter.isDeleting)
                .accessibilityLabel("Workout options")
            }
        }

    }
}

extension CoreBuilder {
    func workoutTemplateDetailView(router: AnyRouter, delegate: WorkoutTemplateDetailDelegate) -> some View {
        WorkoutTemplateDetailView(
            presenter: WorkoutTemplateDetailPresenter(
                interactor: interactor,
                router: CoreRouter(
                    router: router,
                    builder: self
                )
            ),
            delegate: delegate
        )
    }
}

extension CoreRouter {
    func showWorkoutTemplateDetailView(delegate: WorkoutTemplateDetailDelegate) {
        router.showScreen(.push) { router in
            builder.workoutTemplateDetailView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    RouterView { router in
        builder.workoutTemplateDetailView(
            router: router,
            delegate: WorkoutTemplateDetailDelegate(
                workoutTemplate: WorkoutTemplateModel.mock,
                mesocycleId: nil,
                onStartWorkoutPressed: {
                    
                }
            )
        )
    }
    
}
