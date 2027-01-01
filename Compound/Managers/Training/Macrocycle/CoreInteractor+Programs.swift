//
//  CoreInteractor+Programs.swift
//  Compound
//

import Foundation

/// The programs as they were, to go back to.
struct ProgramSnapshot {
    let macrocycles: [Macrocycle]
    let activeMesocycleId: String?
}

/// Something just saved on a Programs screen, and the way back from it.
struct ProgramChange {
    enum Kind { case renamed, moved, takenOut, added, started }

    let kind: Kind
    let undo: @MainActor () async throws -> Void

    /// "Renamed. Undo"
    var undoTitle: String {
        switch kind {
        case .renamed: return String(localized: "Renamed. Undo")
        case .moved: return String(localized: "Moved. Undo")
        case .takenOut: return String(localized: "Taken Out. Undo")
        case .added: return String(localized: "Added. Undo")
        case .started: return String(localized: "Started. Undo")
        }
    }
}

extension CoreInteractor {

    var programSnapshot: ProgramSnapshot {
        ProgramSnapshot(macrocycles: macrocycles, activeMesocycleId: currentUser?.submittedActiveMesocycleId)
    }

    /// Everything about the programs as it was, dates and all.
    func putBackPrograms(_ before: ProgramSnapshot) async throws {
        let now = macrocycles
        for program in before.macrocycles where !now.contains(program) { try await macrocycleManager.save(program) }
        for program in now where !before.macrocycles.contains(where: { $0.id == program.id }) { try await macrocycleManager.delete(program) }
        if let activeId = before.activeMesocycleId, activeId != currentUser?.submittedActiveMesocycleId {
            try await userManager.updateActiveMesocycleId(mesocycleId: activeId)
        }
        refreshWidgetSnapshot()
    }

    /// Saves what the rules in `Macrocycle+Blocks` made of a program.
    func saveMacrocycle(_ macrocycle: Macrocycle) async throws {
        let before = macrocycles
        try await macrocycleManager.save(Self.dated(macrocycle))
        if macrocycle.isFollowed {
            if let mesocycleId = macrocycle.currentMesocycleId, mesocycleId != currentUser?.submittedActiveMesocycleId {
                try await userManager.updateActiveMesocycleId(mesocycleId: mesocycleId)
            }
        } else {
            try await letGoOfBlock(leaving: before.filter { $0.id == macrocycle.id }, with: before.filter { $0.id != macrocycle.id } + [macrocycle])
        }
        refreshWidgetSnapshot()
    }

    /// A new name for a block, wherever it is used. Only the name: changes waiting in its editor still wait. A
    /// program that is this block alone takes it too, and blocks already finished keep the one they had.
    func renameBlock(_ mesocycleId: String, to name: String) async throws {
        guard var block = mesocycles.first(where: { $0.id == mesocycleId }) else { return }
        block.name = name
        try await mesocycleManager.saveMesocycle(mesocycle: block)
        for var program in Program.copies(of: mesocycleId, in: macrocycles) where program.name != name {
            program.name = name
            try await macrocycleManager.save(Self.dated(program))
        }
        refreshWidgetSnapshot()
    }

    /// The program that is this block alone, made and saved if there is none. It isn't started.
    @discardableResult
    func programOfBlock(_ mesocycle: Mesocycle) async throws -> Macrocycle {
        if let program = Program.single(of: mesocycle.id, in: macrocycles) { return program }
        guard let userId else { throw CoreError.noCurrentUser }
        let program = Macrocycle(authorId: userId, name: mesocycle.name, mesocycleIds: [mesocycle.id], status: .notStarted)
        try await macrocycleManager.save(program)
        return program
    }

    /// The user's own copy of a ready-made block, in their library.
    func keepCopy(of prebuilt: Mesocycle) async throws -> Mesocycle {
        guard let userId else { throw CoreError.noCurrentUser }
        let copy = MesocycleManager.copy(of: prebuilt, authorId: userId)
        try await mesocycleManager.saveMesocycle(mesocycle: copy)
        return copy
    }

    /// Its blocks and every workout stay. Of a block started alone more than once, every copy goes, or the next
    /// one would take its place in the list.
    func deleteProgram(_ macrocycle: Macrocycle) async throws {
        let copies = macrocycle.isSingle ? Program.copies(of: macrocycle.blockIds[0], in: macrocycles) : [macrocycle]
        let left = macrocycles.filter { program in !copies.contains { $0.id == program.id } }
        for copy in copies { try await macrocycleManager.delete(copy) }
        try await letGoOfBlock(leaving: copies, with: left)
        refreshWidgetSnapshot()
    }

    /// An ended program's date says which was put away last, so it keeps the one it has.
    private static func dated(_ macrocycle: Macrocycle) -> Macrocycle {
        var macrocycle = macrocycle
        if macrocycle.status != .ended { macrocycle.dateModified = Date() }
        return macrocycle
    }

    /// Changing the programs in `leaving` may leave the profile naming a block that no program follows or has put
    /// away, and the app would take it up again by itself. It then names none. Not nil: the older apps take that back to setting up.
    private func letGoOfBlock(leaving: [Macrocycle], with programs: [Macrocycle]) async throws {
        guard let activeId = currentUser?.submittedActiveMesocycleId else { return }
        let holds = { (program: Macrocycle) in program.status != .notStarted && program.mesocycleIds.contains(activeId) }
        guard leaving.contains(where: holds), !programs.contains(where: { $0.isFollowed || holds($0) }) else { return }
        try await userManager.updateActiveMesocycleId(mesocycleId: Self.noMesocycleId)
    }

    private static let noMesocycleId = "none"
}
