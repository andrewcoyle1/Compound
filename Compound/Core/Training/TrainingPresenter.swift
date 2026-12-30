//
//  TrainingPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 21/10/2025.
//

import SwiftUI

@Observable
@MainActor
class TrainingPresenter {
    
    let interactor: TrainingInteractor
    let router: TrainingRouter
    
    let calendar = Calendar.current
    
    var currentUser: UserModel? {
        interactor.currentUser
    }
    
    var userImageUrl: String? {
        interactor.userImageUrl
    }

    var activeSession: WorkoutSessionModel? {
        interactor.activeSession
    }

    var workoutSessions: [WorkoutSessionModel] {
        interactor.workoutSessions
    }

    var activeMesocycle: Mesocycle? {
        interactor.activeMesocycle
    }
    
    /// A block that is done: its card takes the schedule's place until something comes after it.
    var endedBlock: EndedBlock? {
        interactor.endedBlock
    }

    func onEndedBlockPressed() {
        interactor.trackEvent(event: Event.endedBlockPressed)
        router.showBlockEndView()
    }

    // MARK: - A plan left early

    var pausedPlan: PausedPlan? { interactor.pausedPlan }

    /// Not once it has been counted as done.
    var undoneBlock: UndoneBlock? { interactor.undoneBlock.flatMap { counted.contains($0.block) ? nil : $0 } }

    func onStopPressed(_ reason: PlanStopDelegate.Reason) {
        router.showPlanStopView(delegate: PlanStopDelegate(reason: reason))
    }

    func onUndoneBlockPressed() { router.showUndoneBlockView() }

    func onCarryOnPressed() async {
        guard let pausedPlan else { return }
        do {
            try await interactor.carryOn(pausedPlan)
            interactor.playHaptic(option: .success)
        } catch {
            interactor.trackEvent(event: Event.carryOnFail(error: error))
            router.showAlert(title: String(localized: "Unable to Start"), error: error)
        }
    }

    /// Without a plan, the workout tapped to be the big one; nil is the one left longest.
    var pickedWorkoutId: String?
    
    private let counted: CountedBlocks

    init(
        interactor: TrainingInteractor,
        router: TrainingRouter,
        defaults: UserDefaults = .standard
    ) {
        counted = CountedBlocks(defaults: defaults)
        self.interactor = interactor
        self.router = router
    }
    
    func onViewAppear(delegate: TrainingDelegate) {
        interactor.trackScreenEvent(event: Event.onAppear(delegate: delegate))
    }
    
    func onViewDisappear(delegate: TrainingDelegate) {
        interactor.trackEvent(event: Event.onDisappear(delegate: delegate))
    }
    
    // MARK: - Add Menu

    func onNewMesocyclePressed() {
        router.showCreateMesocycleView(delegate: CreateMesocycleDelegate())
    }

    func onNewWorkoutPressed() {
        router.showCreateWorkoutView(delegate: CreateWorkoutDelegate())
    }

    func onNewExercisePressed() {
        router.showCreateExerciseView()
    }
    
    func onProfilePressed(transitionId: String, namespace: Namespace.ID) {
        router.showProfileViewZoom(transitionId: transitionId, namespace: namespace)
    }
    
    func onStartEmptyWorkoutPressed() {
        startAfterActiveSessionCheck { [weak self] in
            try await self?.interactor.startBlankWorkout()
        }
    }

    /// With a workout already running, asks whether to resume it or replace it.
    private func startAfterActiveSessionCheck(_ start: @escaping @MainActor () async throws -> Void) {
        if activeSession != nil {
            router.showActiveWorkoutAlert(
                onResume: { [weak self] in
                    Task { @MainActor in self?.router.showWorkoutTrackerView() }
                },
                onReplace: { [weak self] in
                    Task { @MainActor in
                        do {
                            try self?.interactor.deleteActiveSession()
                        } catch {
                            self?.interactor.trackEvent(event: Event.deleteActiveSessionFail(error: error))
                        }
                        await self?.startThenShowTracker(start)
                    }
                }
            )
        } else {
            Task { await startThenShowTracker(start) }
        }
    }

    private func startThenShowTracker(_ start: @MainActor () async throws -> Void) async {
        interactor.trackEvent(event: Event.startWorkoutStart)
        do {
            try await start()
            interactor.trackEvent(event: Event.startWorkoutSuccess)
            router.showWorkoutTrackerView()
        } catch {
            interactor.trackEvent(event: Event.startWorkoutFail(error: error))
            router.showSimpleAlert(title: String(localized: "Could Not Start Workout"), subtitle: String(localized: "Please try again."))
        }
    }

    func onDatePressed(date: Date) {
        let sessions = sessionsForDate(date)
        switch sessions.count {
        case 0:
            break
        case 1:
            // Safe: this arm runs only when there is exactly one session.
            openCompletedSession(sessionId: sessions[0].id)
        default:
            showSessionPicker(sessions: sessions)
        }
    }
    
    private func sessionsForDate(_ date: Date) -> [WorkoutSessionModel] {
        interactor.workoutSessions.filter { session in
            session.isFinishedWorkout && calendar.isDate(session.dateCreated, inSameDayAs: date)
        }
    }
        
    private func openCompletedSession(sessionId: String) {
        interactor.trackEvent(event: Event.openCompletedSessionStart)
        guard let session = workoutSessions.first(where: { $0.id == sessionId }) else {
            // The id came from a session this screen was holding a moment ago, so losing it means
            // the sync engine dropped it mid-tap. Returning silently left a Start with no terminal
            // event: the tap looked like a screen nobody opened.
            interactor.trackEvent(event: Event.openCompletedSessionFail(error: TrainingError.sessionNotFound))
            return
        }
        router.showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate(workoutSession: session))
        interactor.trackEvent(event: Event.openCompletedSessionSuccess)
    }

    /// A choice among however many workouts the day holds, so an action sheet: an alert holds
    /// three buttons at most.
    private func showSessionPicker(sessions: [WorkoutSessionModel]) {
        router.showConfirmationDialog(
            title: String(localized: "Multiple Workouts"),
            subtitle: String(localized: "Which workout would you like to open?"),
            buttons: {
                AnyView(
                    VStack {
                        ForEach(sessions) { session in
                            let time = session.dateCreated.formatted(date: .omitted, time: .shortened)
                            Button("\(session.name) · \(time)") {
                                self.openCompletedSession(sessionId: session.id)
                            }
                        }
                        Button("Cancel", role: .cancel) { }
                    }
                )
            }
        )
    }
        
    // MARK: - Library Navigation
    
    func onMesocycleLibraryView() {
        router.showMesocycleLibraryView()
    }

    func onNewMacrocyclePressed() {
        router.showMacrocycleDetailView(delegate: MacrocycleDetailDelegate())
    }
    
    func onChooseMesocyclePressed() {
        router.showMesocycleLibraryView()
    }
    
    func onWorkoutLibraryPressed() {
        router.showWorkoutsView(delegate: WorkoutsDelegate())
    }
    
    func onWorkoutHistoryPressed() {
        router.showWorkoutHistoryView()
    }

    func onExerciseLibraryPressed() {
        router.showExercisesView()
    }

    // MARK: - Search

    /// Training's search field: exercises and workouts. Mesocycles are few enough to browse.
    var searchString: String = ""

    var isSearching: Bool {
        SearchMatch.isSearching(searchString)
    }

    var filteredExercises: [ExerciseModel] {
        interactor.allExercises
            .filter { SearchMatch.matches(searchString, [$0.name, $0.description] + $0.muscleGroups.keys.map(\.rawValue) + $0.alternateNames) }
            .sortedByKeyPath(keyPath: \.name, ascending: true)
    }

    var filteredWorkoutTemplates: [WorkoutTemplateModel] {
        interactor.allWorkoutTemplates
            .filter { SearchMatch.matches(searchString, [$0.name, $0.description] + $0.exercises.map(\.exercise.name)) }
            .sortedByKeyPath(keyPath: \.name, ascending: true)
    }

    var hasSearchResults: Bool {
        !filteredExercises.isEmpty || !filteredWorkoutTemplates.isEmpty
    }

    func onExerciseResultPressed(_ exercise: ExerciseModel) {
        router.showExerciseDetailView(templateId: exercise.id, name: exercise.name, delegate: ExerciseDetailDelegate(), themeColor: nil)
    }

    func onWorkoutResultPressed(_ workout: WorkoutTemplateModel) {
        router.showWorkoutTemplateDetailView(
            delegate: WorkoutTemplateDetailDelegate(
                workoutTemplate: workout,
                mesocycleId: nil,
                onStartWorkoutPressed: { [weak self] in
                    Task { @MainActor in self?.router.showWorkoutTrackerView() }
                }
            )
        )
    }

    /// The row's Start button: the workout starts here rather than after its detail screen.
    func onStartWorkoutResultPressed(_ workout: WorkoutTemplateModel) {
        startAfterActiveSessionCheck { [weak self] in
            try await self?.interactor.startWorkout(for: workout, in: nil)
        }
    }
}

enum TrainingError: LocalizedError {
    case sessionNotFound

    var errorDescription: String? {
        switch self {
        case .sessionNotFound:
            return String(localized: "The workout session is no longer available")
        }
    }
}

extension TrainingPresenter {
    enum Event: LoggableEvent {
        case onAppear(delegate: TrainingDelegate)
        case onDisappear(delegate: TrainingDelegate)
        case endedBlockPressed
        case carryOnFail(error: Error)
        case openCompletedSessionStart
        case openCompletedSessionSuccess
        case openCompletedSessionFail(error: Error)
        case startWorkoutStart
        case startWorkoutSuccess
        case startWorkoutFail(error: Error)
        case deleteActiveSessionFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear:                      return "TrainingView_Appear"
            case .onDisappear:                   return "TrainingView_Disappear"
            case .carryOnFail:                   return "TrainingView_CarryOn_Fail"
            case .endedBlockPressed:             return "TrainingView_EndedBlock_Press"
            case .openCompletedSessionStart:     return "TrainingView_OpenCompletedSession_Start"
            case .openCompletedSessionSuccess:   return "TrainingView_OpenCompletedSession_Success"
            case .openCompletedSessionFail:      return "TrainingView_OpenCompletedSession_Fail"
            case .startWorkoutStart:             return "TrainingView_StartWorkout_Start"
            case .startWorkoutSuccess:           return "TrainingView_StartWorkout_Success"
            case .startWorkoutFail:              return "TrainingView_StartWorkout_Fail"
            case .deleteActiveSessionFail:       return "TrainingView_DeleteActiveSession_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear(delegate: let delegate), .onDisappear(delegate: let delegate):
                return delegate.eventParameters
            case .openCompletedSessionFail(error: let error), .startWorkoutFail(error: let error), .deleteActiveSessionFail(error: let error),
                 .carryOnFail(error: let error):
                return error.eventParameters
            default:
                return nil
            }
        }

        var type: LogType {
            switch self {
            case .openCompletedSessionFail, .startWorkoutFail, .carryOnFail:
                return .severe
            case .deleteActiveSessionFail:
                return .warning
            default:
                return .analytic
            }
        }
    }
}
