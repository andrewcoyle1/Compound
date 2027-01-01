//
//  MesocycleLibraryInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

@MainActor
protocol MesocycleLibraryInteractor: ProgramInteractor {
    var prebuiltMesocycles: [Mesocycle] { get }
    var finishedBlocks: [FinishedBlock] { get }
    func deleteMesocycle(mesocycleId: String) async throws
}

extension CoreInteractor: MesocycleLibraryInteractor { }

/// What a block's plate says, on the Programs pages and where one is picked.
@MainActor
struct BlockShelves {
    private let interactor: MesocycleLibraryInteractor

    init(interactor: MesocycleLibraryInteractor) { self.interactor = interactor }

    var readyMade: [Mesocycle] { interactor.prebuiltMesocycles }

    /// The latest changed first. An easy round belongs to the block it came after, so it is not one to pick.
    var yours: [Mesocycle] {
        interactor.mesocycles.filter { !Mesocycle.isEasyRound($0.id) }.sorted { $0.dateModified > $1.dateModified }
    }

    func blocks(on shelf: BlockShelf) -> [Mesocycle] { shelf == .readyMade ? readyMade : yours }

    /// "4 rounds, in 2 programs", or "6 rounds, done in Dec"
    func detail(of mesocycle: Mesocycle) -> String {
        let rounds = mesocycle.roundsText
        let programs = Program.list(interactor.macrocycles, mesocycles: interactor.mesocycles).count { $0.macrocycle.mesocycleIds.contains(mesocycle.id) }
        if programs > 1 { return String(localized: "\(rounds), in \(programs) programs") }
        guard let ended = interactor.finishedBlocks.filter({ $0.mesocycleId == mesocycle.id }).map(\.endedAt).max() else { return rounds }
        return String(localized: "\(rounds), done in \(ended.formatted(.dateTime.month(.abbreviated)))")
    }
}
