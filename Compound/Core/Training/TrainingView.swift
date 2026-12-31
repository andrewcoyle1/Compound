//
//  TrainingView.swift
//  Compound
//
//  Created by Andrew Coyle on 23/09/2025.
//

import SwiftUI

struct TrainingDelegate {
    var eventParameters: [String: Any]? {
        nil
    }
}

/// What to train next: with a plan, its round; without one, the workout left longest.
struct TrainingView: View {

    @State var presenter: TrainingPresenter
    @State var plan: ActiveMesocyclePresenter
    let delegate: TrainingDelegate

    private let profileTransitionId = "profile_button_transition"

    @Namespace private var namespace
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        content
            .navigationTitle("Training")
            .searchable(
                text: $presenter.searchString,
                placement: .navigationBarDrawer(displayMode: .automatic),
                prompt: Text("Exercises and workouts")
            )
            .minimizingLargeTitleBar()
            .toolbar { toolbarContent }
            .onAppear { presenter.onViewAppear(delegate: delegate) }
            .onDisappear { presenter.onViewDisappear(delegate: delegate) }
    }

    @ViewBuilder
    private var content: some View {
        if presenter.isSearching {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: PlateMetrics.gap) { searchResults }
                    .padding(.horizontal, Spacing.l)
                    .padding(.vertical, Spacing.s)
            }
            .scrollIndicators(.hidden)
            .background(Color.canvas)
        } else if let ended = presenter.endedBlock {
            page { waitingBlock(ended) }
        } else if let mesocycle = presenter.activeMesocycle {
            page {
                undone
                ActiveMesocycleView(presenter: plan, mesocycle: mesocycle)
            }
                .footCard(phase: plan.pickedItemId, foldsBesideTab: true) {
                    ActiveMesocycleFoot(presenter: plan, mesocycle: mesocycle) { presenter.onStartEmptyWorkoutPressed() }
                }
        } else {
            free
        }
    }

    private func page<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView {
            VStack(spacing: PlateMetrics.gap) {
                content()
                library
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .scrollIndicators(.hidden)
        .background(Color.canvas)
    }

    // MARK: - A block that is done

    /// What was done, and the way to what comes next. Training without it is fine.
    @ViewBuilder
    private func waitingBlock(_ ended: EndedBlock) -> some View {
        BlockDoneCard(ended: ended) { presenter.onEndedBlockPressed() }
            .settles(0)
        Button { presenter.onStartEmptyWorkoutPressed() } label: {
            VStack(spacing: Spacing.xxs) {
                Text("Just Train Today")
                Text("It won't count toward a block").plateFont(.note).foregroundStyle(.inkSecondary)
            }
        }
        .buttonStyle(.plateQuietWide)
    }

    @ViewBuilder
    private var undone: some View {
        if let undone = presenter.undoneBlock {
            ChoiceRow(
                title: String(localized: "One left after all"),
                detail: String(localized: "You deleted \(undone.open.dayPlan.name) from \(undone.mesocycle.name)."),
                symbol: Symbol.undo,
                isPicked: false
            ) { presenter.onUndoneBlockPressed() }
        }
    }

    /// The plan that was put away, one tap from going on.
    @ViewBuilder
    private var paused: some View {
        if let paused = presenter.pausedPlan {
            ChoiceRow(
                title: String(localized: "Go On with \(paused.mesocycle.name)"),
                detail: String(localized: "It waits at round \(paused.round). Nothing was lost."),
                symbol: Symbol.start,
                isPicked: false
            ) { Task { await presenter.onCarryOnPressed() } }
        }
    }

    // MARK: - Without a plan

    @ViewBuilder
    private var free: some View {
        let recent = presenter.recentWorkouts()
        if let picked = presenter.picked(in: recent) {
            page {
                paused
                DayRings(
                    days: presenter.lastSevenDays(),
                    selection: Binding(
                        get: { Calendar.current.startOfDay(for: Date()) },
                        set: { presenter.onDatePressed(date: $0) }
                    ),
                    color: .doneMark
                )
                .padding(.vertical, Spacing.xs)
                freePlates(recent, picked: picked)
            }
            .footCard(phase: picked.id, foldsBesideTab: true) {
                FootFigure(figure: presenter.minutes(of: picked), detail: Format.sets(Double(picked.template.plannedSets))) {
                    Button("Start Empty Workout", systemImage: Symbol.quickStart) { presenter.onStartEmptyWorkoutPressed() }
                        .buttonStyle(.plateRound)
                        .leftOutWhenFolded()
                    Button("Start") { presenter.onStartWorkoutResultPressed(picked.template) }
                        .buttonStyle(.platePrimary)
                }
            }
        } else {
            page {
                paused
                emptyBar
            }
                .footCard(foldsBesideTab: true) {
                    HStack(spacing: Spacing.s) {
                        Button("Start Empty Workout", systemImage: Symbol.quickStart) { presenter.onStartEmptyWorkoutPressed() }
                            .buttonStyle(.plateRound)
                            .leftOutWhenFolded()
                        Button("Pick a Plan") { presenter.onChooseMesocyclePressed() }
                            .buttonStyle(.platePrimaryWide)
                    }
                }
        }
    }

    @ViewBuilder
    private func freePlates(_ recent: [RecentWorkout], picked: RecentWorkout) -> some View {
        BigWorkoutPlate(
            label: presenter.label(of: picked, in: recent),
            name: picked.template.name,
            imageName: picked.template.artName,
            isRinged: picked.id == recent.first?.id
        ) {
            presenter.onWorkoutResultPressed(picked.template)
        } middle: {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                if picked.id == recent.first?.id { Text(verbatim: TrainingPresenter.ago(picked.daysAgo)) }
                if let lifted = picked.lifted { Text("\(lifted) last time") }
            }
            .plateFont(.detail)
            .foregroundStyle(.inkSecondary)
        }
        .id(picked.id)
        .settles(0)
        PlateGrid(columns: recent.count > 3 ? 3 : 2) {
            ForEach(Array(recent.filter { $0.id != picked.id }.enumerated()), id: \.element.id) { index, workout in
                SmallWorkoutPlate(name: workout.template.name, imageName: workout.template.artName) {
                    presenter.onWorkoutPicked(workout)
                } foot: {
                    Text(verbatim: TrainingPresenter.ago(workout.daysAgo)).plateFont(.note).foregroundStyle(.inkSecondary)
                }
                .settles(index + 1)
            }
            followPlan.settles(recent.count)
        }
    }

    private var followPlan: some View {
        Button { presenter.onChooseMesocyclePressed() } label: {
            VStack(spacing: Spacing.s) {
                Image(systemName: Symbol.mesocycle).plateFont(.title)
                Text("Follow a Plan").plateFont(.noteStrong).multilineTextAlignment(.center)
            }
            .foregroundStyle(.inkSecondary)
            .padding(Spacing.m)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.height, maxHeight: .infinity)
            .plateSurface(.missing)
        }
        .buttonStyle(.platePress)
    }

    /// Nothing to repeat yet: a bar with nothing on it.
    private var emptyBar: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            LoadedBar(plates: []).accessibilityHidden(true)
            Text("An empty bar").plateFont(.title)
            Text(presenter.hasTrained
                ? "Pick a plan or just start lifting."
                : "Pick a plan or just start lifting. Your first set puts the first plate on.")
                .plateFont(.body)
                .foregroundStyle(.inkSecondary)
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
        .settles(0)
    }

    // MARK: - The library

    /// Everything the user has built or done.
    private var library: some View {
        PlateGrid(columns: 4) {
            LinkPlate(title: String(localized: "Programs"), symbol: Symbol.mesocycle) { presenter.onMesocycleLibraryView() }
            LinkPlate(title: String(localized: "Workouts"), symbol: Symbol.workout) { presenter.onWorkoutLibraryPressed() }
            LinkPlate(title: String(localized: "Exercises"), symbol: Symbol.exercise) { presenter.onExerciseLibraryPressed() }
            LinkPlate(title: String(localized: "History"), symbol: Symbol.history) { presenter.onWorkoutHistoryPressed() }
        }
    }

    // MARK: - Search

    /// Exercises as they look in their library, and workouts with their way to start.
    @ViewBuilder
    private var searchResults: some View {
        let exercises = presenter.filteredExercises
        let workouts = presenter.filteredWorkoutTemplates
        if exercises.isEmpty, workouts.isEmpty {
            EmptyPlate(
                title: String(localized: "Nothing Found"),
                detail: String(localized: "No exercise or workout has “\(presenter.searchString)” in it.")
            )
        }
        if !workouts.isEmpty {
            heading("Workouts")
            ForEach(workouts) { workoutResult($0) }
        }
        if !exercises.isEmpty {
            heading("Exercises")
            LazyVGrid(columns: ExerciseTile.columns(dynamicTypeSize), spacing: PlateMetrics.gap) {
                ForEach(exercises) { exercise in
                    ExerciseTile(name: exercise.name, imageName: Constants.exerciseImageName(for: exercise), focus: MuscleFocus(exercise)) {
                        presenter.onExerciseResultPressed(exercise)
                    }
                }
            }
        }
    }

    private func heading(_ title: LocalizedStringKey) -> some View {
        Text(title).plateFont(.title).padding(.top, Spacing.s).accessibilityAddTraits(.isHeader)
    }

    private func workoutResult(_ workout: WorkoutTemplateModel) -> some View {
        HStack(spacing: Spacing.m) {
            Button { presenter.onWorkoutResultPressed(workout) } label: {
                HStack(spacing: Spacing.m) {
                    ExerciseArtSpace(imageName: workout.artName, focus: workout.exercises.first.flatMap { MuscleFocus($0.exercise) })
                        .frame(width: PlateMetrics.actionWide, height: PlateMetrics.actionWide)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: workout.name).plateFont(.plateTitle)
                        Text(verbatim: workout.exercises.map(\.exercise.name).formatted(.list(type: .and)))
                            .plateFont(.note)
                            .foregroundStyle(.inkSecondary)
                            .lineLimit(2)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.platePress)
            Button("Start") { presenter.onStartWorkoutResultPressed(workout) }
                .buttonStyle(.plateQuiet)
                .fixedSize()
        }
        .padding(PlateMetrics.padding)
        .plateSurface()
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                if presenter.endedBlock == nil, let mesocycle = presenter.activeMesocycle { planActions(mesocycle) }
                Section("New") {
                    Button("Program", systemImage: Symbol.mesocycle) { presenter.onNewMesocyclePressed() }
                    Button("Season", systemImage: Symbol.macrocycle) { presenter.onNewMacrocyclePressed() }
                    Button("Workout", systemImage: Symbol.workout) { presenter.onNewWorkoutPressed() }
                    Button("Exercise", systemImage: Symbol.exercise) { presenter.onNewExercisePressed() }
                }
                Button("Start Empty Workout", systemImage: Symbol.quickStart) { presenter.onStartEmptyWorkoutPressed() }
            } label: {
                Image(systemName: Symbol.add)
            }
            .accessibilityLabel("Add training")
        }

        ToolbarItem(placement: .topBarTrailing) {
            Button { presenter.onWorkoutHistoryPressed() } label: {
                Image(systemName: Symbol.calendar)
            }
            .accessibilityLabel("Workout History")
        }

        ToolbarSpacer(.fixed, placement: .topBarTrailing)

        ToolbarItem(placement: .topBarTrailing) {
            ProfileButton(
                action: {
                    presenter.onProfilePressed(transitionId: profileTransitionId, namespace: namespace)
                },
                imageUrl: presenter.userImageUrl
            )
            .matchedTransitionSource(id: profileTransitionId, in: namespace)
        }
    }

    private func planActions(_ mesocycle: Mesocycle) -> some View {
        Section {
            if let next = plan.next(in: plan.microcycleItems(mesocycle: mesocycle)), next.canSkip {
                Button("Skip \(next.workoutTemplate.name)", systemImage: Symbol.skip) { plan.onSkipPressed(next) }
            }
            Button("Edit Plan", systemImage: Symbol.edit) { plan.onMesocyclePressed(mesocycle: mesocycle) }
            Button("Something Hurts", systemImage: Symbol.health) { presenter.onStopPressed(.hurt) }
            Button("Stop This Plan", systemImage: Symbol.pause) { presenter.onStopPressed(.enough) }
            CoachEntry {
                Button("Ask Coach", systemImage: Symbol.coach) { plan.onAskCoachPressed(mesocycle: mesocycle) }
            }
        } header: {
            Text(verbatim: mesocycle.name)
        }
    }
}

extension CoreBuilder {
    func trainingView(delegate: TrainingDelegate, router: AnyRouter) -> some View {
        let coreRouter = CoreRouter(router: router, builder: self)
        return TrainingView(
            presenter: TrainingPresenter(interactor: interactor, router: coreRouter),
            plan: ActiveMesocyclePresenter(interactor: interactor, router: coreRouter),
            delegate: delegate
        )
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.trainingView(delegate: TrainingDelegate(), router: router)
    }
}
