//
//  PlanMomentScreen.swift
//  Compound
//
//  The plan editor at one moment, for screenshots and previews: the same screens on a plan made up
//  here, with its changes made before the screen shows. Nothing is saved.
//

import SwiftUI

/// Named by the launch argument that opens it, which `scripts/screenshots.sh` finds here.
enum PlanMoment: String, CaseIterable {
    case plan = "STARTSCREEN_PLAN"
    case changed = "STARTSCREEN_PLAN_CHANGED"
    case waiting = "STARTSCREEN_PLAN_WAITING"
    case saved = "STARTSCREEN_PLAN_SAVED"
    case new = "STARTSCREEN_PLAN_NEW"
    case moving = "STARTSCREEN_PLAN_MOVING"
    case workout = "STARTSCREEN_PLAN_WORKOUT"
    case exercise = "STARTSCREEN_PLAN_EXERCISE"
    case swap = "STARTSCREEN_PLAN_SWAP"
    case changes = "STARTSCREEN_PLAN_CHANGES"
    case length = "STARTSCREEN_PLAN_LENGTH"
    case addDay = "STARTSCREEN_PLAN_ADD_DAY"
    case gym = "STARTSCREEN_PLAN_GYM"
    case time = "STARTSCREEN_PLAN_TIME"
    case gaps = "STARTSCREEN_PLAN_GAPS"
}

struct PlanMomentScreen: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: PlanMoment

    @State private var sample: PlanSample?

    var body: some View {
        if let sample {
            screen(sample)
        } else {
            ProgressView().task {
                let sample = PlanSample(base: builder.interactor)
                sample.lay(moment)
                self.sample = sample
            }
        }
    }

    @ViewBuilder
    private func screen(_ sample: PlanSample) -> some View {
        let coreRouter = CoreRouter(router: router, builder: builder)
        let whole = PlanEditorDelegate(editor: sample.editor)
        let row = PlanExerciseDelegate(editor: sample.editor, dayId: "pull", slotId: "pull-0")
        switch moment {
        case .workout:
            PlanWorkoutView(presenter: PlanWorkoutPresenter(
                interactor: sample, router: coreRouter, delegate: PlanWorkoutDelegate(editor: sample.editor, dayId: "pull")
            ))
        case .exercise: PlanExerciseView(presenter: PlanExercisePresenter(interactor: sample, router: coreRouter, delegate: row))
        case .swap: PlanSwapView(presenter: PlanSwapPresenter(interactor: sample, router: coreRouter, delegate: row))
        case .changes: PlanChangesView(presenter: PlanChangesPresenter(interactor: sample, router: coreRouter, delegate: whole))
        case .length: PlanLengthView(presenter: PlanLengthPresenter(interactor: sample, router: coreRouter, delegate: whole))
        case .addDay: PlanAddDayView(presenter: PlanAddDayPresenter(interactor: sample, router: coreRouter, delegate: whole))
        case .gym: PlanGymView(presenter: PlanGymPresenter(
            interactor: sample, router: coreRouter, delegate: PlanGymDelegate(editor: sample.editor, dayId: "pull", gym: PlanSample.hotel)
        ))
        case .time: PlanTimeView(presenter: PlanTimePresenter(
            interactor: sample, router: coreRouter, delegate: PlanWorkoutDelegate(editor: sample.editor, dayId: "pull")
        ))
        case .gaps: PlanGapsView(presenter: PlanGapsPresenter(interactor: sample, router: coreRouter, delegate: whole))
        default: PlanStart(sample: sample, router: coreRouter, moment: moment)
        }
    }
}

/// The plan's own screen, with the taps that lead to the moment.
private struct PlanStart: View {
    let sample: PlanSample
    let moment: PlanMoment
    @State private var presenter: PlanPresenter

    init(sample: PlanSample, router: CoreRouter, moment: PlanMoment) {
        self.sample = sample
        self.moment = moment
        _presenter = State(initialValue: PlanPresenter(
            interactor: sample, router: router, plan: moment == .new ? PlanSample.newPlan : sample.plan, isNew: moment == .new
        ))
    }

    var body: some View {
        PlanView(presenter: presenter).task {
            switch moment {
            case .changed: presenter.editor.keepEditing()
            case .saved:
                presenter.editor.keepEditing()
                await presenter.onMainPressed()
            case .moving: presenter.onChangeOrderPressed()
            default: break
            }
        }
    }
}

/// The app's own interactor with a plan on its third round.
@MainActor
final class PlanSample: PlanEditorInteractor {
    let base: CoreInteractor
    private(set) var plan: Mesocycle
    let allExercises: [ExerciseModel]
    private(set) var workoutSessions: [WorkoutSessionModel] = []
    private var draft: PlanDraft?
    private var version: PlanVersion?
    private let startedAt = Calendar.current.date(byAdding: .day, value: -15, to: Date()) ?? Date()

    private(set) lazy var editor = PlanEditor(interactor: self, plan: plan, isNew: false)

    init(base: CoreInteractor) {
        self.base = base
        allExercises = PrebuiltSeedData.exercises
        plan = Self.plan(from: allExercises)
        workoutSessions = Self.sessions(of: plan, from: startedAt)
    }

    func lay(_ moment: PlanMoment) {
        switch moment {
        case .changed, .waiting, .saved, .workout, .exercise, .changes:
            editor.edit(exercise: "pull-0", in: "pull") {
                $0 = PlanTargets.setting(
                    PlanTargets.withSets(4, $0.setTargets), on: $0, round: 3, scope: moment == .exercise ? .onlyThisRound : .fromNowOn, rounds: 6
                )
            }
            guard moment != .exercise else { return }
            editor.edit(day: "pull") { $0.exercises.removeLast() }
            if moment != .workout { editor.stepRounds(2) }
        case .length: editor.stepRounds(2)
        default: break
        }
    }

    // MARK: - What it starts from

    static var newPlan: Mesocycle {
        Mesocycle(
            id: "sample-new", authorId: "sample", name: "My Plan", icon: "dumbbell", colour: "#FF8D28",
            workoutTemplates: [WorkoutTemplateModel(authorId: "sample", name: PlanDayNames.rest)]
        )
    }

    private static func plan(from library: [ExerciseModel]) -> Mesocycle {
        let days: [(name: String, ids: [String])] = [
            ("Push", ["barbell-bench-press", "dumbbell-seated-shoulder-press", "barbell-incline-bench-press", "cable-rope-pushdown"]),
            ("Pull", ["t-bar-row", "wide-grip-cable-lat-pulldown", "seated-row", "ez-barbell-preacher-curl", "cable-lat-pullover"]),
            ("Legs", ["barbell-squat", "barbell-romanian-deadlift"])
        ]
        var templates = days.map { day in
            let id = day.name.lowercased()
            let exercises = day.ids.enumerated().compactMap { place, exerciseId -> WorkoutTemplateExercise? in
                guard let exercise = library.first(where: { $0.id == "system-\(exerciseId)" }) else { return nil }
                return WorkoutTemplateExercise(id: "\(id)-\(place)", exercise: exercise, setTargets: targets, setRestTimers: false)
            }
            return WorkoutTemplateModel(id: id, authorId: "sample", name: day.name, dateCreated: .distantPast, exercises: exercises)
        }
        templates.append(WorkoutTemplateModel(id: "rest", authorId: "sample", name: PlanDayNames.rest, dateCreated: .distantPast))
        return Mesocycle(
            id: "sample-plan", authorId: "sample", name: "Push Pull Legs", icon: "dumbbell", colour: "#FF8D28", numMicrocycles: 6, deload: .end,
            workoutTemplates: templates
        )
    }

    private static var targets: [SetTarget] {
        (1...3).map { SetTarget(setNumber: $0, minReps: 8, maxReps: 12, rirTarget: 2) }
    }

    /// Two whole rounds and the first workout of the third.
    private static func sessions(of plan: Mesocycle, from start: Date) -> [WorkoutSessionModel] {
        let days = plan.workoutTemplates.filter { !$0.exercises.isEmpty }
        return (0..<(days.count * 2 + 1)).map { index in
            let day = days[index % days.count]
            let date = start.addingTimeInterval(Double(index + 1) * 2 * 86_400)
            return WorkoutSessionModel(
                id: "sample-\(index)", authorId: "sample", name: day.name, workoutTemplateId: day.id, mesocycleId: plan.id,
                dateCreated: date, endedAt: date.addingTimeInterval(Double(day.plannedSets) * 170), exercises: []
            )
        }
    }

    // MARK: - The interactor

    var userId: String? { "sample" }
    var activeMesocycle: Mesocycle? { plan }
    var mesocycles: [Mesocycle] { [plan] }
    var currentGoal: WeightGoal? { base.currentGoal }
    var activeMesocycleRun: MesocycleSchedule.Run? { MesocycleSchedule.Run(mesocycle: plan, startedAt: startedAt) }
    var userWorkoutTemplates: [WorkoutTemplateModel] { base.userWorkoutTemplates }
    func planDraft(planId: String) -> PlanDraft? { planId == plan.id ? draft : nil }
    func keepPlanDraft(_ draft: PlanDraft?, planId: String) { self.draft = draft }
    func planVersion(planId: String) -> PlanVersion? { planId == plan.id ? version : nil }
    func keepPlanVersion(_ version: PlanVersion?, planId: String) { self.version = version }
    /// Free weights and nothing else.
    static var hotel: GymProfileModel {
        var gym = GymProfileModel(id: "sample-hotel", authorId: "sample", name: "Hotel Gym")
        for index in gym.cableMachines.indices { gym.cableMachines[index].isActive = false }
        for index in gym.pinLoadedMachines.indices { gym.pinLoadedMachines[index].isActive = false }
        for index in gym.plateLoadedMachines.indices { gym.plateLoadedMachines[index].isActive = false }
        return gym
    }
    var gymProfiles: [GymProfileModel] { [Self.hotel] }
    var favouriteGymProfile: GymProfileModel? { nil }
    private(set) var standIns: [StandIn] = []
    func keepStandIns(_ new: [StandIn]) { standIns = new.reduce(standIns) { StandIns.adding($1, to: $0) } }
    func dropStandIns(_ ids: [String]) { standIns.removeAll { ids.contains($0.id) } }
    func setActiveMesocycle(mesocycleId: String) async throws { }
    func saveMesocycle(mesocycle: Mesocycle) async throws { plan = mesocycle }
    func deleteMesocycle(mesocycleId: String) async throws { }
    let macrocycles: [Macrocycle] = []
    let currentMacrocycle: Macrocycle? = nil
    let endedBlock: EndedBlock? = nil
    let programSnapshot = ProgramSnapshot(macrocycles: [], activeMesocycleId: nil)
    func putBackPrograms(_ before: ProgramSnapshot) async throws { }
    func saveMacrocycle(_ macrocycle: Macrocycle) async throws { }
    func renameBlock(_ mesocycleId: String, to name: String) async throws { plan.name = name }
    func programOfBlock(_ mesocycle: Mesocycle) async throws -> Macrocycle {
        Macrocycle(authorId: "sample", name: mesocycle.name, mesocycleIds: [mesocycle.id], status: .notStarted)
    }
    func deleteProgram(_ macrocycle: Macrocycle) async throws { }

    func trackEvent(eventName: String, parameters: [String: Any]?, type: LogType) { base.trackEvent(eventName: eventName, parameters: parameters, type: type) }
    func trackEvent(event: AnyLoggableEvent) { base.trackEvent(event: event) }
    func trackEvent(event: LoggableEvent) { base.trackEvent(event: event) }
    func trackScreenEvent(event: LoggableEvent) { base.trackScreenEvent(event: event) }
    func playHaptic(option: HapticOption) { base.playHaptic(option: option) }
    func showAppToast(_ toast: AppToast) { base.showAppToast(toast) }
}

#Preview("Changed") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in PlanMomentScreen(builder: builder, router: router, moment: .changed) }
}

#Preview("An exercise") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in PlanMomentScreen(builder: builder, router: router, moment: .exercise) }
}
