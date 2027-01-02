//
//  MacrocycleDetailInteractor.swift
//  Compound
//

/// The programs, and what the screens may do to one.
@MainActor
protocol ProgramInteractor: GlobalInteractor, LightDayReading {
    var userId: String? { get }
    var mesocycles: [Mesocycle] { get }
    var macrocycles: [Macrocycle] { get }
    var currentMacrocycle: Macrocycle? { get }
    var activeMesocycleRun: MesocycleSchedule.Run? { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var endedBlock: EndedBlock? { get }
    var programSnapshot: ProgramSnapshot { get }
    func putBackPrograms(_ before: ProgramSnapshot) async throws
    func saveMacrocycle(_ macrocycle: Macrocycle) async throws
    func renameBlock(_ mesocycleId: String, to name: String) async throws
    func programOfBlock(_ mesocycle: Mesocycle) async throws -> Macrocycle
    func deleteProgram(_ macrocycle: Macrocycle) async throws
}

@MainActor
protocol MacrocycleDetailInteractor: ProgramInteractor { }

extension CoreInteractor: MacrocycleDetailInteractor { }

extension ProgramInteractor {
    /// A program as it is now, or as it was given while it isn't saved.
    func program(_ macrocycle: Macrocycle) -> Program {
        Program(macrocycles.first { $0.id == macrocycle.id } ?? macrocycle, mesocycles: mesocycles)
    }

    /// How far the block under way has got. Nil for a program that isn't followed.
    func progress(of program: Program) -> MesocycleSchedule.Progress? {
        guard program.macrocycle.isFollowed, let run = activeMesocycleRun, run.mesocycle.id == program.macrocycle.currentMesocycleId else { return nil }
        return MesocycleSchedule.progress(of: run, sessions: workoutSessions)
    }

    /// The names of the other programs with this block in them.
    func otherPrograms(with mesocycleId: String, than macrocycleId: String?) -> [String] {
        Program.list(macrocycles, mesocycles: mesocycles)
            .filter { $0.id != macrocycleId && !$0.isSingle && $0.macrocycle.mesocycleIds.contains(mesocycleId) }
            .map(\.name)
    }
}
