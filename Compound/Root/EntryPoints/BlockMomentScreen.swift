//
//  BlockMomentScreen.swift
//  Compound
//
//  A block or a plan that is done, at one moment, for screenshots and previews: the same screens on a plan
//  and workouts made up here. Nothing is saved.
//

import SwiftUI

/// Named by the launch argument that opens it, which `scripts/screenshots.sh` finds here.
enum BlockMoment: String, CaseIterable {
    case done = "STARTSCREEN_BLOCK_DONE"
    case few = "STARTSCREEN_BLOCK_FEW"
    case waiting = "STARTSCREEN_BLOCK_WAITING"
    case next = "STARTSCREEN_BLOCK_NEXT"
    case easy = "STARTSCREEN_BLOCK_EASY"
    case skipped = "STARTSCREEN_BLOCK_SKIPPED"
    case started = "STARTSCREEN_BLOCK_STARTED"
    case planDone = "STARTSCREEN_BLOCK_PLAN_DONE"
    case planNext = "STARTSCREEN_BLOCK_PLAN_NEXT"
    case finished = "STARTSCREEN_BLOCK_FINISHED"

    fileprivate var isWholePlan: Bool { self == .planDone || self == .planNext || self == .finished }
}

struct BlockMomentScreen: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: BlockMoment

    @State private var opened: Opened?

    private struct Opened {
        let sample: BlockSample
        let presenter: BlockEndPresenter
    }

    var body: some View {
        if let opened {
            switch moment {
            case .done, .few, .planDone: BlockEndView(presenter: opened.presenter)
            case .next, .easy, .skipped, .started, .planNext: BlockNextView(presenter: opened.presenter)
            case .finished: FinishedBlocksView(interactor: opened.sample)
            case .waiting:
                PlanPage(title: "Training", subtitle: "") {
                    if let ended = opened.sample.endedBlock { BlockDoneCard(ended: ended) { } }
                }
            }
        } else {
            ProgressView().task { await open() }
        }
    }

    private func open() async {
        let sample = BlockSample(base: builder.interactor, moment: moment)
        let presenter = BlockEndPresenter(interactor: sample, router: CoreRouter(router: router, builder: builder))
        switch moment {
        case .done: presenter.onRoundPressed(5)
        case .easy: presenter.onChoicePressed(.easyRound)
        case .started: await presenter.onStartPressed()
        default: break
        }
        opened = Opened(sample: sample, presenter: presenter)
    }
}

/// The app's own interactor with somebody else's plan.
@MainActor
struct BlockSample: BlockEndInteractor {
    let base: CoreInteractor
    let mesocycles: [Mesocycle]
    let macrocycle: Macrocycle
    let workoutSessions: [WorkoutSessionModel]

    init(base: CoreInteractor, moment: BlockMoment) {
        self.base = base
        let build = Self.block("Build", rounds: 6)
        let strength = Self.block("Strength", rounds: 4)
        mesocycles = [build, strength]
        let start = Date().addingTimeInterval(-70 * 86_400)
        let halfway = start.addingTimeInterval(41 * 86_400)
        // How many of the eighteen workouts were done, and the round that was missed.
        let done = moment == .few ? 7 : 18
        let missed: Int? = moment == .skipped ? 4 : nil
        let first = Self.sessions(of: build, from: start, count: done, missed: missed, kilograms: 75)
        var plan = Macrocycle(
            id: "sample-macro", authorId: "sample", name: "Push Pull Legs", mesocycleIds: [build.id, strength.id],
            mesocycleStartedAt: start, dateCreated: start, dateModified: start
        )
        plan.skips = Self.skips(of: build, done: done, missed: missed, date: halfway)
        guard moment.isWholePlan else {
            macrocycle = plan
            workoutSessions = first
            return
        }
        if let block = FinishedBlock(run: MesocycleSchedule.Run(mesocycle: build, startedAt: start), iteration: 1, sessions: first) {
            plan = plan.keeping(block)
        }
        macrocycle = plan.goingOn(to: 1, now: halfway)
        workoutSessions = first + Self.sessions(of: strength, from: halfway, count: 12, missed: nil, kilograms: 80)
    }

    // MARK: - Made up

    private static func block(_ name: String, rounds: Int) -> Mesocycle {
        let library = PrebuiltSeedData.exercises
        let days: [(name: String, ids: [String])] = [
            ("Push", ["barbell-bench-press", "dumbbell-seated-shoulder-press"]),
            ("Pull", ["t-bar-row", "wide-grip-cable-lat-pulldown"]),
            ("Legs", ["barbell-squat", "barbell-romanian-deadlift"])
        ]
        let id = name.lowercased()
        return Mesocycle(
            id: "sample-\(id)", authorId: "sample", name: name, icon: "dumbbell", colour: "#FF8D28", numMicrocycles: rounds,
            workoutTemplates: days.map { day in
                WorkoutTemplateModel(
                    id: "\(id)-\(day.name)", authorId: "sample", name: "\(day.name) Day", dateCreated: .distantPast,
                    exercises: day.ids.compactMap { exerciseId in
                        library.first { $0.id == "system-\(exerciseId)" }.map { exercise in
                            WorkoutTemplateExercise(
                                id: "\(id)-\(exerciseId)", exercise: exercise,
                                setTargets: (1...4).map { SetTarget(setNumber: $0, minReps: 6, maxReps: 8, rirTarget: 2) },
                                setRestTimers: false
                            )
                        }
                    }
                )
            }
        )
    }

    /// Every other day, a little heavier and one more set as the rounds go on.
    private static func sessions(of block: Mesocycle, from start: Date, count: Int, missed: Int?, kilograms: Double) -> [WorkoutSessionModel] {
        let days = block.workoutTemplates
        return (0..<count).compactMap { index in
            let round = index / days.count + 1
            guard round != missed else { return nil }
            let day = days[index % days.count]
            let date = start.addingTimeInterval(Double(index + 1) * 2 * 86_400)
            let exercises = day.exercises.enumerated().map { place, slot in
                WorkoutExerciseModel(
                    id: "\(block.id)-\(index)-\(place)", authorId: "sample", templateId: slot.exercise.id, name: slot.exercise.name,
                    trackingMode: .weightReps, index: place + 1, imageName: nil,
                    sets: (1...(2 + min(round, 4))).map { set in
                        WorkoutSetModel(
                            id: "\(block.id)-\(index)-\(place)-\(set)", authorId: "sample", index: set, reps: 8,
                            weightKg: kilograms + Double(round / 3) * 2.5 - Double(place) * 40,
                            isWarmup: false, completedAt: date, dateCreated: date
                        )
                    }
                )
            }
            return WorkoutSessionModel(
                id: "\(block.id)-\(index)", authorId: "sample", name: day.name, workoutTemplateId: day.id, mesocycleId: block.id,
                dateCreated: date, endedAt: date.addingTimeInterval(2_700), exercises: exercises
            )
        }
    }

    /// Whatever wasn't done was skipped, so the block has come to its end.
    private static func skips(of block: Mesocycle, done: Int, missed: Int?, date: Date) -> [CycleSkip] {
        let days = block.workoutTemplates
        return (0..<(days.count * block.numMicrocycles)).compactMap { index in
            let round = index / days.count + 1
            guard index >= done || round == missed else { return nil }
            let position = index % days.count
            return CycleSkip(mesocycleIndex: 0, cycleIndex: round - 1, position: position, templateId: days[position].id, date: date)
        }
    }

    // MARK: - The interactor

    var endedBlock: EndedBlock? {
        let run = mesocycles.first { $0.id == macrocycle.currentMesocycleId }.map {
            MesocycleSchedule.Run(mesocycle: $0, startedAt: macrocycle.mesocycleStartedAt, skips: macrocycle.currentSkips)
        }
        return EndedBlock(macrocycle: macrocycle, run: run, mesocycles: mesocycles, sessions: workoutSessions)
    }

    var finishedBlocks: [FinishedBlock] {
        ((macrocycle.finishedBlocks ?? []) + [endedBlock?.block].compactMap { $0 }).sorted { $0.endedAt > $1.endedAt }
    }

    func startAfterBlock(_ choice: BlockEndChoice, now: Date) async throws -> Macrocycle? {
        endedBlock.flatMap { ended in ended.nextIndex.map { ended.macrocycle.keeping(ended.block).goingOn(to: $0, now: now) } }
    }
    var planBreakUntil: Date? { nil }
    func allowsReminders() async -> Bool { true }
    func startPlanBreak(until date: Date, next: String?) async { }
    func putBackMacrocycle(_ before: Macrocycle) async throws { }

    func getPreference(templateId: String) -> ExerciseUnitPreference { ExerciseUnitPreference(exerciseModelId: templateId) }
    func plannedSession(for template: WorkoutTemplateModel, in mesocycleId: String?, microcycleIndex: Int?) async throws -> WorkoutSessionModel {
        try await base.plannedSession(for: template, in: mesocycleId, microcycleIndex: microcycleIndex)
    }
    func deloadRounding(for exercise: WorkoutExerciseModel) -> (Double) -> Double { base.deloadRounding(for: exercise) }

    func trackEvent(eventName: String, parameters: [String: Any]?, type: LogType) { base.trackEvent(eventName: eventName, parameters: parameters, type: type) }
    func trackEvent(event: AnyLoggableEvent) { base.trackEvent(event: event) }
    func trackEvent(event: LoggableEvent) { base.trackEvent(event: event) }
    func trackScreenEvent(event: LoggableEvent) { base.trackScreenEvent(event: event) }
    func playHaptic(option: HapticOption) { base.playHaptic(option: option) }
    func showAppToast(_ toast: AppToast) { base.showAppToast(toast) }
}

#Preview("A block done") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { BlockMomentScreen(builder: builder, router: $0, moment: .done) }
}

#Preview("What's next") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { BlockMomentScreen(builder: builder, router: $0, moment: .next) }
}
