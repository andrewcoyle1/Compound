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

struct TrainingView<CalendarHeaderView: View, ActiveMesocycleView: View>: View {

    @State var presenter: TrainingPresenter
    let delegate: TrainingDelegate

    let profileTransitionId: String = "profile_button_transition"
    
    @ViewBuilder var calendarHeader: (CalendarHeaderDelegate, Binding<Bool>) -> CalendarHeaderView
    @ViewBuilder var activeMesocycleContent: (Mesocycle) -> ActiveMesocycleView

    @Namespace private var namespace

    @State private var isCalendarExpanded = false

    var body: some View {
        List {
            if presenter.isSearching {
                searchResults
            } else {
                if let ended = presenter.endedBlock {
                    waitingBlock(ended)
                } else if let mesocycle = presenter.activeMesocycle {
                    activeMesocycleContent(mesocycle)
                } else {
                    noScheduleView
                }

                librarySection
            }
        }
        .navigationTitle("Training")
        .searchable(
            text: $presenter.searchString,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: Text("Exercises and workouts")
        )
        .minimizingLargeTitleBar()
        .scrollIndicators(.hidden)
        .toolbar {
            toolbarContent
        }
        .onAppear { presenter.onViewAppear(delegate: delegate) }
        .onDisappear { presenter.onViewDisappear(delegate: delegate) }
        .safeAreaBar(edge: .top) {
            calendarHeader(
                CalendarHeaderDelegate(
                    onDatePressed: { date in
                        presenter.onDatePressed(date: date)
                    },
                    // Tapping a day opens that day's session; the screen has no "selected day"
                    // state for a highlight to reflect.
                    showsSelection: false,
                    markersByDay: {
                        presenter.loggedWorkoutMarkersByDay()
                    }
                ),
                $isCalendarExpanded
            )
        }
    }

    /// What was done, and the way to what comes next. Training without it is fine.
    private func waitingBlock(_ ended: EndedBlock) -> some View {
        Section {
            BlockDoneCard(ended: ended) { presenter.onEndedBlockPressed() }
                .removeListRowFormatting()
            ListRowButton(title: "Just Train Today", subtitle: "It won't count toward a block", systemImage: Symbol.workout) {
                presenter.onStartEmptyWorkoutPressed()
            }
        }
    }

    private var noScheduleView: some View {
        Section {
            ContentUnavailableView {
                Label("No Active Mesocycle", systemImage: Symbol.mesocycle)
            } description: {
                Text("Add a mesocycle to start compounding.")
            } actions: {
                Button {
                    presenter.onChooseMesocyclePressed()
                } label: {
                    Text("Choose Mesocycle")
                        .foregroundStyle(.onAction)
                }
                .buttonStyle(.borderedProminent)
                .tint(.action)
            }
        }
    }

    /// Everything the user has built or done: macrocycles, mesocycles, workouts, exercises and the
    /// history.
    private var librarySection: some View {
        Section("Library") {
            ListRowButton(title: "Macrocycles", systemImage: Symbol.macrocycle) {
                presenter.onMacrocyclesPressed()
            }
            ListRowButton(title: "Plans You Finished", systemImage: Symbol.finish) {
                presenter.onFinishedBlocksPressed()
            }
            ListRowButton(title: "Mesocycles", systemImage: Symbol.library) {
                presenter.onMesocycleLibraryView()
            }
            ListRowButton(title: "Workouts", systemImage: Symbol.workout) {
                presenter.onWorkoutLibraryPressed()
            }
            ListRowButton(title: "Exercises", systemImage: Symbol.exercise) {
                presenter.onExerciseLibraryPressed()
            }
            ListRowButton(title: "Workout History", systemImage: Symbol.history) {
                presenter.onWorkoutHistoryPressed()
            }
        }
    }

    @ViewBuilder
    private var searchResults: some View {
        if presenter.hasSearchResults {
            SearchResultSection(title: String(localized: "Exercises"), items: presenter.filteredExercises) {
                presenter.onExerciseResultPressed($0)
            }
            if !presenter.filteredWorkoutTemplates.isEmpty {
                Section("Workouts") {
                    ForEach(presenter.filteredWorkoutTemplates) { workout in
                        workoutResultRow(workout)
                    }
                }
            }
        } else {
            ContentUnavailableView.search(text: presenter.searchString)
                .removeListRowFormatting()
        }
    }

    private func workoutResultRow(_ workout: WorkoutTemplateModel) -> some View {
        let subtitle = workout.exercises.map { $0.exercise.name }.joined(separator: ", ")
        return HStack(spacing: Spacing.m) {
            Button {
                presenter.onWorkoutResultPressed(workout)
            } label: {
                ListRow(title: workout.name, subtitle: subtitle.isEmpty ? nil : subtitle, imageName: workout.imageURL)
                    .contentShape(.rect)
            }
            .foregroundStyle(.primary)
            Button("Start") {
                presenter.onStartWorkoutResultPressed(workout)
            }
            .buttonStyle(.borderedProminent)
            // The label is drawn on the accent, so it needs onAccent, not the accent's own colour.
            .foregroundStyle(.onAccent)
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button {
                    presenter.onStartEmptyWorkoutPressed()
                } label: {
                    Label("Start Empty Workout", systemImage: Symbol.start)
                }
                Divider()
                Button {
                    presenter.onNewMacrocyclePressed()
                } label: {
                    Label("New Macrocycle", systemImage: Symbol.macrocycle)
                }
                Button {
                    presenter.onNewMesocyclePressed()
                } label: {
                    Label("New Mesocycle", systemImage: Symbol.mesocycle)
                }
                Button {
                    presenter.onNewWorkoutPressed()
                } label: {
                    Label("New Workout", systemImage: Symbol.workout)
                }
                Button {
                    presenter.onNewExercisePressed()
                } label: {
                    Label("New Exercise", systemImage: Symbol.exercise)
                }
            } label: {
                Image(systemName: Symbol.add)
            }
            .accessibilityLabel("Add training")
        }
        
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                isCalendarExpanded = true
            } label: {
                Image(systemName: Symbol.calendar)
            }
            .accessibilityLabel("Show calendar")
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
}

extension CoreBuilder {
    func trainingView(delegate: TrainingDelegate, router: AnyRouter) -> some View {
        TrainingView(
            presenter: TrainingPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate,
            calendarHeader: { calendarDelegate, isCalendarExpanded in
                self.calendarHeaderView(
                    router: router,
                    delegate: calendarDelegate,
                    isCalendarExpanded: isCalendarExpanded
                )
            },
            activeMesocycleContent: { mesocycle in
                self.activeMesocycleView(
                    router: router,
                    delegate: ActiveMesocycleDelegate(mesocycle: mesocycle)
                )
            }
        )
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    let delegate = TrainingDelegate()
    RouterView { router in
        builder.trainingView(delegate: delegate, router: router)
    }
}
