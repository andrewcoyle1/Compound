//
//  ProgramSpies.swift
//  CompoundUnitTests
//
//  The Programs screens share their interactor's reads, so their tests share this one. It keeps what is saved,
//  so that a screen can be followed through a change and its Undo.
//

import Foundation
@testable import Compound

@MainActor
final class SpyProgramInteractor: SpyGlobalInteractor, MesocycleLibraryInteractor, MacrocycleDetailInteractor, ProgramStartInteractor {
    struct Failure: Error { }
    struct Start: Equatable {
        let programId: String
        let place: Int
        let round: Int
    }

    var userId: String? = "me"
    var mesocycles: [Mesocycle] = []
    var macrocycles: [Macrocycle] = []
    var workoutSessions: [WorkoutSessionModel] = []
    var prebuiltMesocycles: [Mesocycle] = []
    var finishedBlocks: [FinishedBlock] = []
    var endedBlock: EndedBlock?
    /// Set for an account whose block has no program around it.
    var loneRun: MesocycleSchedule.Run?
    var fails = false
    private(set) var started: [Start] = []
    private(set) var deletedPrograms: [String] = []
    private(set) var deletedBlocks: [String] = []

    var currentMacrocycle: Macrocycle? { macrocycles.first(where: \.isFollowed) }
    var activeMesocycle: Mesocycle? { activeMesocycleRun?.mesocycle }
    var activeMesocycleRun: MesocycleSchedule.Run? {
        guard let current = currentMacrocycle, let block = mesocycles.first(where: { $0.id == current.currentMesocycleId }) else { return loneRun }
        return MesocycleSchedule.Run(
            mesocycle: block, startedAt: current.mesocycleStartedAt, skips: current.currentSkips, firstMicrocycleIndex: current.startMicrocycleIndex ?? 0
        )
    }

    var programSnapshot: ProgramSnapshot { ProgramSnapshot(macrocycles: macrocycles, activeMesocycleId: nil) }
    func putBackPrograms(_ before: ProgramSnapshot) async throws { macrocycles = before.macrocycles }

    func saveMacrocycle(_ macrocycle: Macrocycle) async throws {
        if fails { throw Failure() }
        macrocycles = macrocycles.filter { $0.id != macrocycle.id } + [macrocycle]
    }

    func renameBlock(_ mesocycleId: String, to name: String) async throws {
        if fails { throw Failure() }
        for index in mesocycles.indices where mesocycles[index].id == mesocycleId { mesocycles[index].name = name }
    }

    func programOfBlock(_ mesocycle: Mesocycle) async throws -> Macrocycle {
        if fails { throw Failure() }
        return Macrocycle(id: "of-\(mesocycle.id)", authorId: "me", name: mesocycle.name, mesocycleIds: [mesocycle.id], status: .notStarted)
    }

    func deleteProgram(_ macrocycle: Macrocycle) async throws {
        if fails { throw Failure() }
        deletedPrograms.append(macrocycle.id)
    }

    func deleteMesocycle(mesocycleId: String) async throws {
        if fails { throw Failure() }
        deletedBlocks.append(mesocycleId)
    }

    func startMacrocycle(_ macrocycle: Macrocycle, atMesocycle mesocycleIndex: Int, microcycle microcycleIndex: Int) async throws {
        if fails { throw Failure() }
        started.append(Start(programId: macrocycle.id, place: mesocycleIndex, round: microcycleIndex))
    }
}

@MainActor
final class SpyProgramRouter: SpyScreenRouter, MesocycleLibraryRouter, MacrocycleDetailRouter, ProgramStartRouter, NewProgramRouter {
    private(set) var edits: [EditMesocycleDelegate] = []
    private(set) var starts: [ProgramStartDelegate] = []
    private(set) var newPrograms: [NewProgramDelegate] = []
    private(set) var readyMade: [PrebuiltMesocycleDetailDelegate] = []
    private(set) var programs: [MacrocycleDetailDelegate] = []
    private(set) var designs: [MesocycleDesignDelegate] = []
    private(set) var imports: [ImportProgramDelegate] = []
    private(set) var workouts: [WorkoutTemplateDetailDelegate] = []

    func showEditMesocycleView(delegate: EditMesocycleDelegate) { edits.append(delegate) }
    func showProgramStartView(delegate: ProgramStartDelegate) { starts.append(delegate) }
    func showNewProgramView(delegate: NewProgramDelegate) { newPrograms.append(delegate) }
    func showPrebuiltMesocycleDetailView(delegate: PrebuiltMesocycleDetailDelegate) { readyMade.append(delegate) }
    func showMacrocycleDetailView(delegate: MacrocycleDetailDelegate) { programs.append(delegate) }
    func showMesocycleDesignView(delegate: MesocycleDesignDelegate) { designs.append(delegate) }
    func showImportProgramView(delegate: ImportProgramDelegate) { imports.append(delegate) }
    func showWorkoutTemplateDetailView(delegate: WorkoutTemplateDetailDelegate) { workouts.append(delegate) }
    func showImportProgramView() { record("import") }
    func showLibraryBlocksView(delegate: MesocycleLibraryDelegate, shelf: BlockShelf) { record("all-\(shelf)") }
    func showNewProgramBlocksView(delegate: NewProgramDelegate, shelf: BlockShelf) { record("all-\(shelf)") }
    func showCreateMesocycleView(delegate: CreateMesocycleDelegate) { record(delegate.isPushed ? "create-pushed" : "create") }
    func showFinishedBlocksView() { record("finished") }
    func showShareToFollowerView(delegate: ShareToFollowerDelegate) { record("share") }
    func showWorkoutTrackerView() { record("tracker") }
    func showBlockEndView() { record("blockEnd") }
    func dismissScreen() { record("back") }
}

/// Build (6 rounds), Strength (4) and Peak (3), of two workouts and a rest day.
@MainActor
enum ProgramFixtures {
    static let date = Date(timeIntervalSince1970: 1_790_000_000)

    static func block(_ id: String, rounds: Int = 4, modified: TimeInterval = 0) -> Mesocycle {
        Mesocycle(
            id: id, authorId: "me", name: id.capitalized, icon: "dumbbell", colour: "#FF0000", numMicrocycles: rounds,
            workoutTemplates: [
                PlanFixtures.day("\(id)-push", [PlanFixtures.slot("bench")]),
                PlanFixtures.day("\(id)-rest", []),
                PlanFixtures.day("\(id)-pull", [PlanFixtures.slot("row")])
            ],
            dateCreated: date, dateModified: date.addingTimeInterval(modified)
        )
    }

    static func program(
        _ id: String, _ blocks: [String], _ status: Macrocycle.Status = .notStarted, at place: Int = 0, modified: TimeInterval = 0
    ) -> Macrocycle {
        Macrocycle(
            id: id, authorId: "me", name: id.capitalized, mesocycleIds: blocks, status: status, mesocycleIndex: place, mesocycleStartedAt: date,
            dateCreated: date, dateModified: date.addingTimeInterval(modified)
        )
    }

    static var blocks: [Mesocycle] { [block("build", rounds: 6), block("strength"), block("peak", rounds: 3)] }

    /// Winter is followed, on round 3 of its second block. Summer waits, and has that block too.
    static func followed() -> SpyProgramInteractor {
        let interactor = SpyProgramInteractor()
        interactor.mesocycles = blocks
        var winter = program("winter", ["build", "strength", "peak"], .active, at: 1)
        winter.startMicrocycleIndex = 2
        interactor.macrocycles = [winter, program("summer", ["strength", "build"])]
        return interactor
    }
}
