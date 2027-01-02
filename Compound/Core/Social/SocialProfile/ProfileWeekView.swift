//
//  ProfileWeekView.swift
//  Compound
//
//  The workouts of one week, opened from the weeks on a profile.
//

import SwiftUI

struct ProfileWeekDelegate {
    let week: TrainingWeek
    /// The reader's own, which also leads to all their workouts.
    let isOwn: Bool
    /// Not from the reader's page as a friend sees it: a workout opened there would be their own to edit.
    var canOpen = true
}

@MainActor
protocol ProfileWeekInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var allExercises: [ExerciseModel] { get }
}

extension CoreInteractor: ProfileWeekInteractor { }

@MainActor
protocol ProfileWeekRouter: GlobalRouter {
    func showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate)
    func showWorkoutHistoryView()
}

extension CoreRouter: ProfileWeekRouter { }

@Observable
@MainActor
final class ProfileWeekPresenter {
    private let interactor: ProfileWeekInteractor
    private let router: ProfileWeekRouter
    let delegate: ProfileWeekDelegate

    init(interactor: ProfileWeekInteractor, router: ProfileWeekRouter, delegate: ProfileWeekDelegate) {
        self.interactor = interactor
        self.router = router
        self.delegate = delegate
    }

    /// Oldest first. The reader's own are read live, so that one changed or deleted from here is right on the way back.
    var sessions: [WorkoutSessionModel] {
        guard delegate.isOwn else { return delegate.week.sessions }
        let ids = Set(delegate.week.sessions.map(\.id))
        return interactor.workoutSessions.filter { ids.contains($0.id) }.sorted { $0.dateCreated < $1.dateCreated }
    }

    func onViewAppear() {
        interactor.trackEvent(eventName: "ProfileWeekView_Appear", parameters: nil, type: .analytic)
    }

    /// "today", "yesterday", "Friday", "December 12"
    func when(_ session: WorkoutSessionModel) -> String {
        if Calendar.current.isDateInToday(session.dateCreated) { return String(localized: "today") }
        if Calendar.current.isDateInYesterday(session.dateCreated) { return String(localized: "yesterday") }
        return CircleWords.day(session.dateCreated)
    }

    /// The weight lifted in the reader's unit, or the sets where nothing was.
    func figure(of session: WorkoutSessionModel) -> (value: String, unit: String) {
        guard session.loggedVolumeKg > 0 else { return (session.loggedSetCount.formatted(), String(localized: "sets")) }
        let unit: ExerciseWeightUnit = interactor.currentUser?.submittedWeightUnitPreference == .pounds ? .pounds : .kilograms
        let value = UnitConversion.convertWeight(session.loggedVolumeKg, to: unit)
        return (value.formatted(.number.precision(.fractionLength(0))), unit.abbreviation)
    }

    func imageName(of session: WorkoutSessionModel) -> String? {
        session.exercises.lazy.compactMap { $0.imageName(in: self.interactor.allExercises) }.first
    }

    func onSessionPressed(_ session: WorkoutSessionModel) {
        router.showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate(workoutSession: session))
    }

    func onAllWorkoutsPressed() {
        interactor.trackEvent(eventName: "ProfileWeekView_AllWorkouts_Pressed", parameters: nil, type: .analytic)
        router.showWorkoutHistoryView()
    }
}

struct ProfileWeekView: View {
    @State var presenter: ProfileWeekPresenter

    @Environment(\.ownExerciseMuscles) private var ownExerciseMuscles

    var body: some View {
        PlanPage(title: presenter.delegate.week.title(), subtitle: String(localized: "\(presenter.sessions.count) workouts")) {
            PlateGrid {
                ForEach(presenter.sessions) { session in
                    if presenter.delegate.canOpen {
                        Button { presenter.onSessionPressed(session) } label: { plate(session) }.buttonStyle(.platePress)
                    } else {
                        plate(session)
                    }
                }
            }
            if presenter.delegate.isOwn {
                Button("All Workouts", systemImage: Symbol.history) { presenter.onAllWorkoutsPressed() }
                    .buttonStyle(PickStyle(isPicked: false, isWide: true))
            }
        }
        .onAppear { presenter.onViewAppear() }
    }

    private func plate(_ session: WorkoutSessionModel) -> some View {
        let figure = presenter.figure(of: session)
        return ArtPlate(
            title: session.name,
            figure: figure.value,
            unit: figure.unit,
            detail: presenter.when(session),
            imageName: presenter.imageName(of: session),
            focus: ownExerciseMuscles.first(in: session)
        )
    }
}

extension CoreBuilder {
    func profileWeekView(router: AnyRouter, delegate: ProfileWeekDelegate) -> some View {
        ProfileWeekView(presenter: ProfileWeekPresenter(
            interactor: interactor, router: CoreRouter(router: router, builder: self), delegate: delegate
        ))
    }
}

extension CoreRouter {
    func showProfileWeekView(delegate: ProfileWeekDelegate) {
        router.showScreen(.push) { router in builder.profileWeekView(router: router, delegate: delegate) }
    }
}

#Preview {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    let interval = DateInterval(start: .now.addingTimeInterval(-4 * 86_400), duration: 7 * 86_400)
    RouterView { router in
        builder.profileWeekView(router: router, delegate: ProfileWeekDelegate(
            week: TrainingWeek(interval: interval, sessions: Array(WorkoutSessionModel.mocks.prefix(4)), isBreak: false), isOwn: false
        ))
    }
}
