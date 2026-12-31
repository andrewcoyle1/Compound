//
//  TrainingMomentScreen.swift
//  Compound
//
//  The Training tab at one moment, for screenshots and previews: the same screen on a plan and workouts
//  made up here. Nothing is saved.
//

import SwiftUI

/// Named by the launch argument that opens it, which `scripts/screenshots.sh` finds here.
enum TrainingMoment: String, CaseIterable {
    /// Seven places a round, two of them rest, and one workout skipped.
    case longRound = "STARTSCREEN_TRAINING_LONG_ROUND"
    case shortRound = "STARTSCREEN_TRAINING_SHORT_ROUND"
    case easyRound = "STARTSCREEN_TRAINING_EASY_ROUND"
    case manyRounds = "STARTSCREEN_TRAINING_MANY_ROUNDS"
    case underWay = "STARTSCREEN_TRAINING_UNDER_WAY"
    case noPlan = "STARTSCREEN_TRAINING_NO_PLAN"
    case firstDay = "STARTSCREEN_TRAINING_FIRST_DAY"
}

struct TrainingMomentScreen: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: TrainingMoment

    var body: some View {
        let sample = TrainingSample(base: builder.interactor, moment: moment)
        let coreRouter = CoreRouter(router: router, builder: builder)
        TrainingView(
            presenter: TrainingPresenter(interactor: sample, router: coreRouter),
            plan: ActiveMesocyclePresenter(interactor: sample, router: coreRouter),
            delegate: TrainingDelegate()
        )
    }
}

/// The app's own interactor with somebody else's plan.
@MainActor
struct TrainingSample: TrainingInteractor, ActiveMesocycleInteractor, WorkoutInteractor {
    let base: CoreInteractor
    let activeMesocycleRun: MesocycleSchedule.Run?
    let workoutSessions: [WorkoutSessionModel]
    let allWorkoutTemplates: [WorkoutTemplateModel]
    let activeSession: WorkoutSessionModel?

    init(base: CoreInteractor, moment: TrainingMoment) {
        self.base = base
        let plan = Self.plan(moment)
        let start = Date().addingTimeInterval(-26 * 86_400)
        allWorkoutTemplates = plan.workoutTemplates.filter { !$0.exercises.isEmpty }
        switch moment {
        case .firstDay:
            activeMesocycleRun = nil
            workoutSessions = []
        case .noPlan:
            activeMesocycleRun = nil
            workoutSessions = Self.sessions(of: plan, from: Date().addingTimeInterval(-19 * 86_400), count: 9)
        case .longRound:
            // The third round, with Pull skipped and Push done.
            let skip = CycleSkip(mesocycleIndex: 0, cycleIndex: 2, position: 1, templateId: plan.workoutTemplates[1].id, date: Date())
            activeMesocycleRun = MesocycleSchedule.Run(mesocycle: plan, startedAt: start, skips: [skip])
            workoutSessions = Self.sessions(of: plan, from: start, count: 15)
        case .shortRound, .underWay:
            activeMesocycleRun = MesocycleSchedule.Run(mesocycle: plan, startedAt: start)
            workoutSessions = Self.sessions(of: plan, from: start, count: 8)
        case .easyRound:
            activeMesocycleRun = MesocycleSchedule.Run(mesocycle: plan, startedAt: start)
            workoutSessions = Self.sessions(of: plan, from: start, count: 9)
        case .manyRounds:
            activeMesocycleRun = MesocycleSchedule.Run(mesocycle: plan, startedAt: start)
            workoutSessions = Self.sessions(of: plan, from: start, count: 13)
        }
        activeSession = moment == .underWay ? Self.underWay(plan.workoutTemplates[2]) : nil
    }

    // MARK: - Made up

    private static func plan(_ moment: TrainingMoment) -> Mesocycle {
        let push = day("Push", ["barbell-bench-press", "dumbbell-seated-shoulder-press"])
        let pull = day("Pull", ["t-bar-row", "wide-grip-cable-lat-pulldown"])
        let legs = day("Legs", ["barbell-squat", "barbell-romanian-deadlift"])
        let rest = day("Rest", [])
        let days: [WorkoutTemplateModel]
        switch moment {
        case .longRound:
            days = [
                push, pull, rest, legs, day("Upper", ["dumbbell-seated-shoulder-press", "t-bar-row"]),
                day("Lower", ["barbell-romanian-deadlift", "barbell-squat"]), rest
            ]
        default:
            days = [push, pull, legs]
        }
        return Mesocycle(
            id: "sample-plan", authorId: "sample", name: "Build", icon: "dumbbell", colour: "#FF8D28",
            numMicrocycles: moment == .manyRounds ? 12 : moment == .easyRound ? 4 : 6, deload: .end,
            workoutTemplates: days
        )
    }

    private static func day(_ name: String, _ ids: [String]) -> WorkoutTemplateModel {
        let library = PrebuiltSeedData.exercises
        return WorkoutTemplateModel(
            id: "sample-\(name.lowercased())", authorId: "sample", name: name, dateCreated: .distantPast,
            exercises: ids.compactMap { id in library.first { $0.id == "system-\(id)" } }.map { exercise in
                WorkoutTemplateExercise(
                    id: "\(name)-\(exercise.id)", exercise: exercise,
                    setTargets: (1...4).map { SetTarget(setNumber: $0, minReps: 8, maxReps: 12, rirTarget: 2) },
                    setRestTimers: false
                )
            }
        )
    }

    /// The first `count` places of the plan, rest days among them, one after the other up to yesterday.
    private static func sessions(of plan: Mesocycle, from start: Date, count: Int) -> [WorkoutSessionModel] {
        let days = plan.workoutTemplates
        let step = max(Date().timeIntervalSince(start) - 86_400, 86_400) / Double(count)
        return (0..<count).map { index in
            let day = days[index % days.count]
            let date = start.addingTimeInterval(Double(index + 1) * step)
            return WorkoutSessionModel(
                id: "sample-\(index)", authorId: "sample", name: day.name, workoutTemplateId: day.id, mesocycleId: plan.id,
                dateCreated: date, endedAt: day.exercises.isEmpty ? date : date.addingTimeInterval(2_700),
                exercises: day.exercises.enumerated().map { place, slot in
                    // Not the same every time, so that there is something to compare.
                    logged(slot, place: place, sets: (index + place).isMultiple(of: 5) ? 3 : 4, kilograms: 60 + Double(index / days.count) * 2.5, date: date)
                },
                isRestDay: day.exercises.isEmpty
            )
        }
    }

    private static func underWay(_ day: WorkoutTemplateModel) -> WorkoutSessionModel {
        WorkoutSessionModel(
            id: "sample-now", authorId: "sample", name: day.name, workoutTemplateId: day.id, mesocycleId: "sample-plan",
            dateCreated: Date().addingTimeInterval(-900), exercises: []
        )
    }

    private static func logged(_ slot: WorkoutTemplateExercise, place: Int, sets: Int, kilograms: Double, date: Date) -> WorkoutExerciseModel {
        WorkoutExerciseModel(
            id: "\(slot.id)-\(Int(date.timeIntervalSince1970))", authorId: "sample", templateId: slot.exercise.id, name: slot.exercise.name,
            trackingMode: .weightReps, index: place + 1, imageName: nil,
            sets: (1...sets).map { set in
                WorkoutSetModel(
                    id: "\(slot.id)-\(set)", authorId: "sample", index: set, reps: 10, weightKg: kilograms - Double(place) * 20,
                    isWarmup: false, completedAt: date, dateCreated: date
                )
            }
        )
    }

    // MARK: - The interactor

    var activeMesocycle: Mesocycle? { activeMesocycleRun?.mesocycle }
    var endedBlock: EndedBlock? { nil }
    var pausedPlan: PausedPlan? { nil }
    var undoneBlock: UndoneBlock? { nil }
    func carryOn(_ paused: PausedPlan) async throws { }
    var currentUser: UserModel? { base.currentUser }
    var userImageUrl: String? { base.userImageUrl }
    var allExercises: [ExerciseModel] { base.allExercises }

    func startWorkout(for template: WorkoutTemplateModel, in mesocycleId: String?) async throws { }
    func startWorkout(for template: WorkoutTemplateModel, in mesocycleId: String?, microcycleIndex: Int?) async throws { }
    func startBlankWorkout() async throws { }
    func updateActiveSession(_ session: WorkoutSessionModel) throws { }
    func deleteActiveSession() throws { }
    func skipScheduledWorkout(_ slot: MesocycleSchedule.Slot) async throws { }
    func saveWorkoutSession(_ session: WorkoutSessionModel) async throws { }
    func deleteWorkoutSession(id: String) async throws { }

    func trackEvent(eventName: String, parameters: [String: Any]?, type: LogType) { base.trackEvent(eventName: eventName, parameters: parameters, type: type) }
    func trackEvent(event: AnyLoggableEvent) { base.trackEvent(event: event) }
    func trackEvent(event: LoggableEvent) { base.trackEvent(event: event) }
    func trackScreenEvent(event: LoggableEvent) { base.trackScreenEvent(event: event) }
    func playHaptic(option: HapticOption) { base.playHaptic(option: option) }
    func showAppToast(_ toast: AppToast) { base.showAppToast(toast) }
}

#Preview("A long round") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { TrainingMomentScreen(builder: builder, router: $0, moment: .longRound) }
}

#Preview("Without a plan") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { TrainingMomentScreen(builder: builder, router: $0, moment: .noPlan) }
}
