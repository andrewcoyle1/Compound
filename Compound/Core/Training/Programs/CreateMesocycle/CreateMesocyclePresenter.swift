import SwiftUI

@Observable
@MainActor
class CreateMesocyclePresenter {

    private let interactor: CreateMesocycleInteractor
    private let router: CreateMesocycleRouter
    /// Resumes onboarding, when the plan is made there.
    private let onComplete: (@Sendable () -> Void)?
    private let isPushed: Bool

    /// The workouts done lately, as a round. Read once, so that their new ids hold still.
    let recent: [WorkoutTemplateModel]

    init(interactor: CreateMesocycleInteractor, router: CreateMesocycleRouter, delegate: CreateMesocycleDelegate = CreateMesocycleDelegate(), now: Date = .now) {
        self.interactor = interactor
        self.router = router
        self.onComplete = delegate.onComplete
        isPushed = delegate.isPushed
        let workouts = interactor.userId.map { userId in
            PlanFromWorkouts.workouts(
                sessions: interactor.workoutSessions,
                templates: interactor.mesocycles.flatMap(\.workoutTemplates) + interactor.userWorkoutTemplates,
                library: interactor.allExercises,
                authorId: userId,
                now: now
            )
        } ?? []
        // One workout is not a round to follow.
        recent = workouts.count > 1 ? workouts : []
    }

    func onViewAppear() { interactor.trackScreenEvent(event: Event.onAppear) }
    func onViewDisappear() { interactor.trackEvent(event: Event.onDisappear) }

    /// Pushed, it has the system's back button, as in onboarding.
    var canClose: Bool { onComplete == nil && !isPushed }

    func onClosePressed() { router.dismissEnvironment() }

    // MARK: - What you've been doing

    var recentArt: [ExercisePicture] { ExercisePicture.few(of: recent.compactMap(\.exercises.first).map(\.exercise)) }

    func onRecentPressed() {
        guard !recent.isEmpty, let userId = interactor.userId else { return }
        open(Mesocycle(authorId: userId, name: "", icon: PlanLook.icon, colour: PlanLook.firstHex, workoutTemplates: recent), from: "recent")
    }

    // MARK: - Another plan

    var yours: [Mesocycle] {
        // An easy round belongs to the block it came after, so it is not a plan to pick.
        interactor.mesocycles.filter { !Mesocycle.isEasyRound($0.id) }
    }

    func onReadyMadePressed() { router.showPlanPickView(delegate: PlanPickDelegate(kind: .readyMade, onComplete: onComplete)) }

    func onYoursPressed() { router.showPlanPickView(delegate: PlanPickDelegate(kind: .yours, onComplete: onComplete)) }

    /// A copy, so that the one it came from stays as it is.
    func onYoursPicked(_ mesocycle: Mesocycle) {
        guard let userId = interactor.userId else { return showSignedOut() }
        var copy = MesocycleManager.copy(of: mesocycle, authorId: userId)
        copy.name = PlanNames.unique(copy.name, taken: interactor.mesocycles.map(\.name))
        open(copy, from: "own")
    }

    /// Previews the program, whose Start resumes onboarding once it is the active mesocycle.
    func onProgramPressed(_ mesocycle: Mesocycle) {
        interactor.trackEvent(event: Event.programPressed(mesocycleId: mesocycle.id, isRecommended: mesocycle.id == recommendedProgram?.id))
        router.showPrebuiltMesocycleDetailView(
            delegate: PrebuiltMesocycleDetailDelegate(mesocycle: mesocycle, isMakingAPlan: true, onStarted: onComplete)
        )
    }

    // MARK: - A file, or nothing

    /// What a file becomes is saved and not started, which leaves onboarding with nothing to follow.
    var canImport: Bool { onComplete == nil }

    func onImportPressed() {
        router.showImportProgramView(delegate: ImportProgramDelegate { [weak self] _ in self?.router.dismissEnvironment() })
    }

    /// Read on the phone, then checked like a file.
    func onPhotoPressed() {
        router.showImportProgramView(delegate: ImportProgramDelegate(isPhoto: true) { [weak self] _ in self?.router.dismissEnvironment() })
    }

    // MARK: - Never lifted

    /// A first day of three machines, for someone who hasn't trained with the app yet.
    var firstDay: WorkoutTemplateModel? {
        guard !interactor.workoutSessions.contains(where: \.isFinishedWorkout) else { return nil }
        return FirstDay.workout(library: interactor.allExercises)
    }

    func onFirstDayPressed() {
        guard let firstDay else { return }
        interactor.trackEvent(event: Event.started(from: "first_day"))
        router.showWorkoutTemplateDetailView(delegate: WorkoutTemplateDetailDelegate(
            workoutTemplate: firstDay,
            mesocycleId: nil,
            onStartWorkoutPressed: { [weak self] in
                Task { @MainActor in self?.router.showWorkoutTrackerView() }
            }
        ))
    }

    func onNothingPressed() {
        guard let userId = interactor.userId else { return showSignedOut() }
        open(MesocycleDesignDelegate.empty(authorId: userId).plan, from: "nothing")
    }

    private func open(_ plan: Mesocycle, from start: String) {
        interactor.trackEvent(event: Event.started(from: start))
        router.showMesocycleDesignView(delegate: MesocycleDesignDelegate(plan: plan, onComplete: onComplete))
    }

    /// Reachable: the account arrives on the sync engine's own task, and a button that does nothing looks broken.
    private func showSignedOut() {
        router.showSimpleAlert(title: String(localized: "Unable to Create Block"), subtitle: String(localized: "Please try again."))
    }

    // MARK: - The ready-made ones

    /// The program matched to how often the user said they exercise, shown first. Nil when they
    /// have not said, or it is not one of the shipped programs.
    var recommendedProgram: Mesocycle? {
        guard let id = Self.recommendedProgramId(for: interactor.currentUser?.submittedExerciseFrequency) else { return nil }
        return interactor.prebuiltMesocycles.first { $0.id == id }
    }

    /// Every other shipped program, fewest workouts a week first.
    var otherPrograms: [Mesocycle] {
        interactor.prebuiltMesocycles
            .filter { $0.id != recommendedProgram?.id }
            .sorted { (workoutsPerMicrocycle(of: $0), $0.name) < (workoutsPerMicrocycle(of: $1), $1.name) }
    }

    /// Two or fewer sessions a week, or none yet, start on full body; three or four on an upper and
    /// lower split; five or more on push/pull/legs. 5/3/1 is never the suggestion: it asks for
    /// experience a first program cannot assume.
    static func recommendedProgramId(for frequency: ExerciseFrequency?) -> String? {
        switch frequency {
        case .never, .oneToTwo: return "program-full-body"
        case .threeToFour: return "program-upper-lower"
        case .fiveToSix, .daily: return "program-push-pull-legs"
        case nil: return nil
        }
    }

    func workoutsPerMicrocycle(of mesocycle: Mesocycle) -> Int {
        mesocycle.workoutTemplates.filter { !$0.exercises.isEmpty }.count
    }

    /// "8 rounds, picked for how often you train"
    func detail(of mesocycle: Mesocycle) -> String {
        let rounds = String(localized: "\(mesocycle.numMicrocycles) rounds")
        guard mesocycle.id == recommendedProgram?.id else { return rounds }
        return String(localized: "\(rounds), picked for how often you train")
    }
}

extension CreateMesocyclePresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case programPressed(mesocycleId: String, isRecommended: Bool)
        case started(from: String)

        var eventName: String {
            switch self {
            case .onAppear: return "CreateProgramView_Appear"
            case .onDisappear: return "CreateProgramView_Disappear"
            case .programPressed: return "CreateProgramView_Program_Pressed"
            case .started: return "CreateProgramView_Started"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .programPressed(let mesocycleId, let isRecommended):
                return ["program_id": mesocycleId, "is_recommended": isRecommended]
            case .started(let from): return ["from": from]
            default: return nil
            }
        }

        var type: LogType { .analytic }
    }
}
