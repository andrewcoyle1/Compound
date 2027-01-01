import SwiftUI

@MainActor
protocol PlanEditorRouter: GlobalRouter {
    func showPlanWorkoutView(delegate: PlanWorkoutDelegate)
    func showPlanExerciseView(delegate: PlanExerciseDelegate)
    func showPlanSwapView(delegate: PlanExerciseDelegate)
    func showPlanChangesView(delegate: PlanEditorDelegate)
    func showPlanLengthView(delegate: PlanEditorDelegate)
    func showPlanAddDayView(delegate: PlanEditorDelegate)
    func showExercisesPickerView(delegate: ExercisesPickerDelegate)
    func showSwapExercisePickerView(delegate: SwapExerciseDelegate, onSelect: @escaping (ExerciseModel) -> Void)
    func showSetTargetView(delegate: SetTargetDelegate)
    func showRenameWorkoutTemplateModelView(delegate: RenameWorkoutTemplateModelDelegate)
    func showPlanNameView(delegate: PlanNameDelegate)
    func showPlanRoundsView(delegate: PlanExerciseDelegate)
    func showPlanGymView(delegate: PlanGymDelegate)
    func showPlanTimeView(delegate: PlanWorkoutDelegate)
    func showPlanGapsView(delegate: PlanEditorDelegate)
    func showShareToFollowerView(delegate: ShareToFollowerDelegate)
    func showProgramStartView(delegate: ProgramStartDelegate)
    func showNewProgramView(delegate: NewProgramDelegate)
    func showWorkoutTemplateDetailView(delegate: WorkoutTemplateDetailDelegate)
    func showWorkoutTrackerView()
    func showBlockEndView()
    /// Restated so a test double's override is dispatched.
    func dismissScreen()
}

extension CoreRouter: PlanEditorRouter { }

/// The plan being edited, for a screen about the whole of it.
struct PlanEditorDelegate {
    let editor: PlanEditor
}

/// One of its workouts.
struct PlanWorkoutDelegate {
    let editor: PlanEditor
    let dayId: String
}

/// One exercise of a workout.
struct PlanExerciseDelegate {
    let editor: PlanEditor
    let dayId: String
    let slotId: String
}

extension CoreRouter {
    func showRenameWorkoutTemplateModelView(delegate: RenameWorkoutTemplateModelDelegate) {
        router.showScreen(.sheetConfig(config: .half)) { router in
            builder.renameWorkoutTemplateModelView(router: router, delegate: delegate)
        }
    }
}
