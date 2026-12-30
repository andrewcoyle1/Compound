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
    func showEditMesocycleColourIconView(colour: String, icon: String, onSave: @escaping (String, String) -> Void)
    func showShareToFollowerView(delegate: ShareToFollowerDelegate)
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
        router.showScreen(.sheetConfig(config: .compact)) { router in
            builder.renameWorkoutTemplateModelView(router: router, delegate: delegate)
        }
    }

    func showEditMesocycleColourIconView(colour: String, icon: String, onSave: @escaping (String, String) -> Void) {
        router.showScreen(.sheetConfig(config: .half)) { router in
            builder.editMesocycleColourIconView(router: router, colour: colour, icon: icon, onSave: onSave)
        }
    }
}
