import SwiftUI

@MainActor
protocol CreateMesocycleRouter: GlobalRouter {
    func showPlanPickView(delegate: PlanPickDelegate)
    func showPrebuiltMesocycleDetailView(delegate: PrebuiltMesocycleDetailDelegate)
    func showMesocycleDesignView(delegate: MesocycleDesignDelegate)
    func showImportProgramView(delegate: ImportProgramDelegate)
    func showWorkoutTemplateDetailView(delegate: WorkoutTemplateDetailDelegate)
    func showWorkoutTrackerView()
    func dismissEnvironment()
}

extension CoreRouter: CreateMesocycleRouter { }
