import SwiftUI

@MainActor
protocol GymRackRouter: GlobalRouter {
    func showRackAddView(delegate: RackAddDelegate)
    /// A bar with no number on it, on the same presenter.
    func showBarWeighView(presenter: RackAddPresenter)
    func showRackItemView(delegate: RackItemDelegate)
    func showRackMachinesView(delegate: RackMachinesDelegate)
    func showGymEquipmentListView(delegate: GymProfileDelegate)
    func showEditWeightRangeView(delegate: EditWeightRangeDelegate)
    func showEditStackMachineView<Machine: StackMachine>(machine: Binding<Machine>)
    func showMachineLevelsView(delegate: MachineLevelsDelegate)
    func showEditPlateLoadedMachineView(plateLoadedMachine: Binding<PlateLoadedMachine>)
    func showAddGymMachineView(delegate: AddGymMachineDelegate)
    /// A requirement, so that a test sees the page close.
    func dismissScreen()
    /// Back from weighing a bar to adding it.
    func dismissLastScreen()
}

extension CoreRouter: GymRackRouter { }

/// Opens a machine's own page, from whichever page is on top.
@MainActor
struct RackMachineOpener {
    let host: GymProfilePresenter
    let router: GymRackRouter
    let unit: ExerciseWeightUnit

    /// Its weight stack, or what it weighs empty.
    func open(_ kind: EquipmentKind, id: String) {
        switch kind {
        case .cableMachine: openStack(in: \.cableMachines, id: id)
        case .pinLoadedMachine: openStack(in: \.pinLoadedMachines, id: id)
        case .plateLoadedMachine:
            guard let machine = host.gymProfile.plateLoadedMachines.first(where: { $0.id == id }) else { return }
            router.showEditPlateLoadedMachineView(plateLoadedMachine: host.binding(for: \.plateLoadedMachines, id: id, fallback: machine))
        default: break
        }
    }

    /// How many levels it has, for a machine with only numbers on it.
    func openLevels(_ kind: EquipmentKind, id: String) {
        switch kind {
        case .cableMachine: openLevels(in: \.cableMachines, id: id)
        case .pinLoadedMachine: openLevels(in: \.pinLoadedMachines, id: id)
        default: break
        }
    }

    private func openLevels<Machine: StackMachine>(in list: WritableKeyPath<GymProfileModel, [Machine]>, id: String) {
        guard let machine = host.gymProfile[keyPath: list].first(where: { $0.id == id }) else { return }
        let whole = host.binding(for: list, id: id, fallback: machine)
        router.showMachineLevelsView(delegate: MachineLevelsDelegate(
            machineName: machine.name,
            levels: Binding(get: { whole.wrappedValue.levels }, set: { whole.wrappedValue.levels = $0 })
        ))
    }

    /// Every stack it has, for a machine with more than one.
    func openStacks(_ kind: EquipmentKind, id: String) {
        switch kind {
        case .cableMachine: openStackList(in: \.cableMachines, id: id)
        case .pinLoadedMachine: openStackList(in: \.pinLoadedMachines, id: id)
        default: break
        }
    }

    private func openStack<Machine: StackMachine>(in list: WritableKeyPath<GymProfileModel, [Machine]>, id: String) {
        guard let machine = host.gymProfile[keyPath: list].first(where: { $0.id == id }) else { return }
        guard machine.levels == nil else { return openLevels(in: list, id: id) }
        let stacks = machine.ranges.filter(\.isActive)
        // The one a set uses (`WeightStepper`).
        guard let stack = stacks.first(where: { $0.unit == unit }) ?? stacks.first(where: { $0.id == machine.defaultRangeId }) ?? stacks.first else {
            return openStackList(in: list, id: id)
        }
        let whole = host.binding(for: list, id: id, fallback: machine)
        router.showEditWeightRangeView(delegate: EditWeightRangeDelegate(
            equipmentName: machine.name,
            range: Binding(
                get: { whole.wrappedValue.ranges.first { $0.id == stack.id } ?? stack },
                set: { changed in
                    guard let index = whole.wrappedValue.ranges.firstIndex(where: { $0.id == stack.id }) else { return }
                    whole.wrappedValue.ranges[index] = changed
                }
            ),
            machine: machine.equipmentRef,
            onOnlyNumbers: { openLevels(in: list, id: id) }
        ))
    }

    private func openStackList<Machine: StackMachine>(in list: WritableKeyPath<GymProfileModel, [Machine]>, id: String) {
        guard let machine = host.gymProfile[keyPath: list].first(where: { $0.id == id }) else { return }
        router.showEditStackMachineView(machine: host.binding(for: list, id: id, fallback: machine))
    }
}
