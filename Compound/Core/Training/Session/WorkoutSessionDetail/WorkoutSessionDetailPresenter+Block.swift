//
//  WorkoutSessionDetailPresenter+Block.swift
//  Compound
//

import Foundation

extension WorkoutSessionDetailPresenter {

    /// The block that ended with this workout, for the summary right after it.
    func blockEnded(by session: WorkoutSessionModel) -> EndedBlock? {
        interactor.endedBlock.flatMap { $0.block.mesocycleId == session.mesocycleId ? $0 : nil }
    }

    func onEndedBlockPressed() {
        router.showBlockEndView()
    }
}
