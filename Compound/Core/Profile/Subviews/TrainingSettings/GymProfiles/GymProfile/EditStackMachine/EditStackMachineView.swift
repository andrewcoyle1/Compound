import SwiftUI

struct EditStackMachineView<Machine: StackMachine>: View {

    @State var presenter: EditStackMachinePresenter<Machine>

    var body: some View {
        let unit = presenter.selectedUnit
        let ids = presenter.filteredWeightIDs(for: unit)
        KitWeightsPage(
            title: presenter.machine.name,
            unit: $presenter.selectedUnit,
            ids: ids,
            addTitle: String(localized: "Add a Stack"),
            onAdd: presenter.onAddPressed,
            onDelete: { presenter.deleteWeights(at: IndexSet(integer: $0), weightIDs: ids) },
            before: {
                if presenter.isCustom { TextPlate(title: "Name", text: $presenter.machine.name) }
             },
            tile: {
                let stack = presenter.bindingForWeight(id: $0, fallbackUnit: unit)
                KitTile(title: stack.wrappedValue.name, detail: GymEquipmentFormat.stack(stack.wrappedValue), isHere: stack.isActive) {
                    Button("Edit Stack") { presenter.onEditRangePressed(range: stack) }
                        .buttonStyle(PickStyle(isPicked: false, isWide: true, isOnCanvas: false))
                }
             },
            after: { EmptyView() }
        )
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }
}

extension CoreBuilder {

    func editStackMachineView<Machine: StackMachine>(router: AnyRouter, machine: Binding<Machine>) -> some View {
        EditStackMachineView(
            presenter: EditStackMachinePresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                machineBinding: machine
            )
        )
    }
}

extension CoreRouter {

    func showEditStackMachineView<Machine: StackMachine>(machine: Binding<Machine>) {
        // Pushed inside the Profile sheet: browsing a list is a push, and only the Add form above it
        // is a sheet, so at most one modal sits over Profile.
        router.showScreen(.push) { router in
            builder.editStackMachineView(router: router, machine: machine)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    return RouterView { router in
        builder.editStackMachineView(router: router, machine: Binding.constant(CableMachine.mock))
    }
}
