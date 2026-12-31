//
//  FinishedBlocksView.swift
//  Compound
//

import SwiftUI

/// Every block done, the latest first. It only reads, so it has no presenter.
struct FinishedBlocksView: View {
    let interactor: BlockEndInteractor

    var body: some View {
        let blocks = interactor.finishedBlocks
        PlanPage(title: String(localized: "Plans You Finished"), subtitle: String(localized: "\(blocks.count) blocks")) {
            if blocks.isEmpty {
                EmptyPlate(
                    title: String(localized: "No Finished Blocks Yet"),
                    detail: String(localized: "A block shows up here once its last workout is done."),
                    scene: .bar
                )
            }
            LazyVStack(spacing: PlateMetrics.gap) {
                ForEach(blocks) { block in
                    BlockBarCard(title: block.name, detail: BlockWords.day(block.endedAt), block: block, line: line(block))
                }
            }
        }
        .onAppear { interactor.trackScreenEvent(event: BlockEndPresenter.Event.onAppear(isPlanDone: false)) }
    }

    /// The exercise with most sets in it: "Bench Press, 75 kg × 8 to 85 kg × 8".
    private func line(_ block: FinishedBlock) -> String? {
        guard !block.isTooFewToTell, let lift = BlockLift.lifts(in: block, sessions: interactor.workoutSessions).first else {
            return BlockWords.workouts(block)
        }
        let unit = interactor.getPreference(templateId: lift.id).weightUnit
        let last = BlockWords.set(lift.last, unit: unit)
        return lift.isTheSame ? "\(lift.name), \(last)" : String(localized: "\(lift.name), \(BlockWords.set(lift.first, unit: unit)) to \(last)")
    }
}
