//
//  MacrocycleDetailRouter.swift
//  Compound
//

import SwiftUI

@MainActor
protocol MacrocycleDetailRouter: GlobalRouter {
    func showEditMesocycleView(delegate: EditMesocycleDelegate)
    func showProgramStartView(delegate: ProgramStartDelegate)
    func showNewProgramView(delegate: NewProgramDelegate)
    func showWorkoutTemplateDetailView(delegate: WorkoutTemplateDetailDelegate)
    func showWorkoutTrackerView()
    func showBlockEndView()
    /// Restated so a test double's override is dispatched.
    func dismissScreen()
}

extension CoreRouter: MacrocycleDetailRouter { }

extension GlobalRouter {
    /// Nothing trained is lost with a program, which is worth saying before it goes.
    func showDeleteProgramAlert(_ program: Program, onDelete: @escaping @MainActor () async -> Void) {
        var lines = [String(localized: "Its blocks and your workouts stay.")]
        if program.macrocycle.isFollowed { lines.append(String(localized: "You stop following it.")) }
        if !(program.macrocycle.finishedBlocks ?? []).isEmpty { lines.append(String(localized: "Its blocks leave Finished Blocks.")) }
        showAlert(title: String(localized: "Delete \(program.name)?"), subtitle: lines.joined(separator: " ")) {
            AnyView(
                Group {
                    Button("Delete Program", role: .destructive) { Task { await onDelete() } }
                    Button("Cancel", role: .cancel) { }
                }
            )
        }
    }
}
