import SwiftUI

@MainActor
protocol MuscleGroupsRouter: GlobalRouter, AskCoachRouter {
    func showMuscleView(delegate: MuscleDelegate)
    func showMuscleGroupDetailView(muscle: Muscles, delegate: MuscleGroupDetailDelegate, themeColor: Color?)
    func showMuscleBalanceView()
    func showEditMesocycleView(delegate: EditMesocycleDelegate)
    func showWorkoutsView(delegate: WorkoutsDelegate)
}

extension CoreRouter: MuscleGroupsRouter { }
