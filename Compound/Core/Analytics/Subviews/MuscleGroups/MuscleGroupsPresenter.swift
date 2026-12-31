import SwiftUI

@Observable
@MainActor
class MuscleGroupsPresenter {

    private let interactor: MuscleGroupsInteractor
    private let router: MuscleGroupsRouter
    private let calendar = Calendar.current

    private(set) var loads: [MuscleLoad] = []

    init(interactor: MuscleGroupsInteractor, router: MuscleGroupsRouter) {
        self.interactor = interactor
        self.router = router
    }

    /// Those with a set in the last seven days, the most trained first.
    var trained: [MuscleLoad] { loads.filter { $0.sets > 0 } }

    /// Full from 10 sets, soft from 4, as the legend says.
    var shades: [Muscles: MuscleShade] {
        trained.reduce(into: [:]) { shades, load in
            switch load.tier {
            case .productive, .high: shades[load.muscle] = .full
            case .maintaining: shades[load.muscle] = .soft
            case .belowMaintenance: break
            }
        }
    }

    /// The names of the rest: "Neck, Obliques".
    var restingNames: String? {
        let names = loads.filter { $0.sets == 0 }.map(\.muscle.name)
        return names.isEmpty ? nil : names.formatted(.list(type: .and, width: .narrow))
    }

    var underBandCount: Int { trained.count(where: \.isUnderBand) }

    func onViewAppear() {
        loads = MuscleLoad.all(sessions: interactor.workoutSessions, exercises: interactor.allExercises, calendar: calendar)
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    func onMusclePressed(_ muscle: Muscles) {
        router.showMuscleView(delegate: MuscleDelegate(muscle: muscle))
    }

    func onMuscleBalancePressed() {
        router.showMuscleBalanceView()
    }

    func onStartWorkoutPressed() {
        router.showWorkoutsView(delegate: WorkoutsDelegate())
    }
}

extension MuscleGroupsPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear

        var eventName: String {
            switch self {
            case .onAppear:    return "MuscleGroupsView_Appear"
            case .onDisappear: return "MuscleGroupsView_Disappear"
            }
        }

        var parameters: [String: Any]? { nil }
        var type: LogType { .analytic }
    }
}
