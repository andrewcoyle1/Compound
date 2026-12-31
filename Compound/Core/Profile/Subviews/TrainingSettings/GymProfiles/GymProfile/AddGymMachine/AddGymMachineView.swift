import SwiftUI

struct AddGymMachineDelegate {
    var onAdd: (GymMachineDraft) -> Void
}

struct AddGymMachineView: View {

    @State var presenter: AddGymMachinePresenter

    var body: some View {
        SheetFrame(detents: [.large]) {
            SheetTitle(title: String(localized: "Add Machine"))
            SegmentPills(options: AddGymMachinePresenter.kinds, selection: $presenter.kind) { $0.machineKindTitle }
            TextPlate(title: "Name", text: $presenter.name)
            PlateRows(
                note: String(localized: "Exercises for the chosen machine use this one too. With None, it is a machine of its own that you can pick when creating an exercise.")
            ) {
                let machines = presenter.catalogueMachines
                MenuRow(
                    name: String(localized: "Works as"),
                    options: [nil] + machines.map { Optional($0.ref.equipmentId) },
                    selection: $presenter.worksAs
                ) { id in
                    machines.first { $0.ref.equipmentId == id }?.name ?? String(localized: "None")
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { presenter.onDismissPressed() }
            }
        }
        .footActions {
            Button("Add Machine", systemImage: Symbol.add) { presenter.onSavePressed() }
                .buttonStyle(.platePrimaryWide)
                .disabled(!presenter.canSave)
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }
}

extension CoreBuilder {

    func addGymMachineView(router: AnyRouter, delegate: AddGymMachineDelegate) -> some View {
        AddGymMachineView(
            presenter: AddGymMachinePresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            )
        )
    }
}

extension CoreRouter {

    /// The new machine is handed over once the sheet is down, so the editor it opens is pushed
    /// on the gym screen rather than lost under a closing sheet.
    func showAddGymMachineView(delegate: AddGymMachineDelegate) {
        var added: GymMachineDraft?
        router.showScreen(
            .sheet,
            onDidDismiss: {
                if let added { delegate.onAdd(added) }
            },
            destination: { router in
                builder.addGymMachineView(router: router, delegate: AddGymMachineDelegate { added = $0 })
            }
        )
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    return RouterView { router in
        builder.addGymMachineView(router: router, delegate: AddGymMachineDelegate { _ in })
    }
}
