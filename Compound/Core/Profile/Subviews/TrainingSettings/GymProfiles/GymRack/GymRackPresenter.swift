import SwiftUI

/// One of a gym's machines.
struct RackMachine: Identifiable, Equatable {
    let kind: EquipmentKind
    let instanceId: String
    let name: String
    let imageName: String?
    /// The owner's own or a second one: it can be deleted, not only taken off.
    let isCustom: Bool

    var id: String { "\(kind.rawValue):\(instanceId)" }
    var hasStacks: Bool { kind != .plateLoadedMachine }
}

@Observable
@MainActor
class GymRackPresenter {

    private let interactor: GymRackInteractor
    private let router: GymRackRouter
    /// Holds the gym and saves it, for this page and those opened from it.
    let host: GymProfilePresenter
    private let art: MachineArt

    init(interactor: GymRackInteractor, router: GymRackRouter, host: GymProfilePresenter) {
        self.interactor = interactor
        self.router = router
        self.host = host
        art = MachineArt(exercises: interactor.allExercises)
    }

    var unit: ExerciseWeightUnit { interactor.rackUnit }

    var title: String {
        let name = host.gymProfile.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? String(localized: "New Gym") : name
    }

    func items(_ kind: RackKind) -> [RackItem] { host.gymProfile.rack(kind, unit: unit) }

    var machines: [RackMachine] {
        let gym = host.gymProfile
        return (list(gym.cableMachines) + list(gym.pinLoadedMachines) + list(gym.plateLoadedMachines))
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func list<Machine: CustomizableMachine>(_ machines: [Machine]) -> [RackMachine] {
        machines.filter(\.isActive).map {
            RackMachine(kind: Machine.kind, instanceId: $0.id, name: $0.name, imageName: $0.imageName ?? art.image(for: $0.equipmentRef), isCustom: $0.isCustom)
        }
    }

    // MARK: - Lifecycle

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    /// Leaving, or opening something over it: what was changed is saved either way.
    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
        host.onAppInactive()
    }

    func onAppInactive() { host.onAppInactive() }

    // MARK: - Pressed

    func onAddPressed(_ kind: RackKind) {
        router.showRackAddView(delegate: RackAddDelegate(host: host, kind: kind))
    }

    func onItemPressed(_ item: RackItem) {
        interactor.playHaptic(option: .selection)
        router.showRackItemView(delegate: RackItemDelegate(host: host, item: item))
    }

    func onAddMachinePressed() {
        let opener = opener
        router.showRackMachinesView(delegate: RackMachinesDelegate(host: host) { opener.open($0, id: $1) })
    }

    func onMachinePressed(_ machine: RackMachine) {
        interactor.playHaptic(option: .selection)
        opener.open(machine.kind, id: machine.instanceId)
    }

    func onStacksPressed(_ machine: RackMachine) {
        opener.openStacks(machine.kind, id: machine.instanceId)
    }

    func onOnlyNumbersPressed(_ machine: RackMachine) {
        opener.openLevels(machine.kind, id: machine.instanceId)
    }

    func onDuplicatePressed(_ machine: RackMachine) {
        switch machine.kind {
        case .cableMachine: host.onDuplicateMachinePressed(in: \.cableMachines, id: machine.instanceId)
        case .pinLoadedMachine: host.onDuplicateMachinePressed(in: \.pinLoadedMachines, id: machine.instanceId)
        default: host.onDuplicateMachinePressed(in: \.plateLoadedMachines, id: machine.instanceId)
        }
    }

    /// Off, not gone: adding it again brings back how it was set up. The owner's own is deleted, and
    /// asks first.
    func onRemovePressed(_ machine: RackMachine) {
        let gym = host.gymProfile
        switch machine.kind {
        case .cableMachine: remove(gym.cableMachines.first { $0.id == machine.instanceId }, in: \.cableMachines)
        case .pinLoadedMachine: remove(gym.pinLoadedMachines.first { $0.id == machine.instanceId }, in: \.pinLoadedMachines)
        default: remove(gym.plateLoadedMachines.first { $0.id == machine.instanceId }, in: \.plateLoadedMachines)
        }
    }

    private func remove<Machine: CustomizableMachine>(_ machine: Machine?, in list: WritableKeyPath<GymProfileModel, [Machine]>) {
        guard let machine else { return }
        if machine.isCustom { return host.onDeleteMachinePressed(machine: machine) }
        host.binding(for: list, id: machine.id, fallback: machine).wrappedValue.isActive = false
        interactor.playHaptic(option: .success)
    }

    /// Benches, belts, medicine balls and the rest, with the gym's photo.
    func onEverythingElsePressed() {
        host.onAppInactive()
        router.showGymEquipmentListView(delegate: GymProfileDelegate(gymProfile: host.gymProfile, onEdited: { [host] in host.take($0) }))
    }

    private var opener: RackMachineOpener { RackMachineOpener(host: host, router: router, unit: unit) }
}

extension GymRackPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear

        var eventName: String {
            switch self {
            case .onAppear: "GymRackView_Appear"
            case .onDisappear: "GymRackView_Disappear"
            }
        }

        var parameters: [String: Any]? { nil }
        var type: LogType { .analytic }
    }
}
