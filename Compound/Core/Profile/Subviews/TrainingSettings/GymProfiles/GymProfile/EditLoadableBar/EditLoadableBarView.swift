import SwiftUI

struct EditLoadableBarView: View {

    @State var presenter: EditLoadableBarPresenter

    var body: some View {
        let unit = presenter.selectedUnit
        let ids = presenter.filteredWeightIDs(for: unit).sorted { presenter.weightValue(for: $0) < presenter.weightValue(for: $1) }
        KitWeightsPage(
            title: presenter.loadableBar.name,
            unit: $presenter.selectedUnit,
            ids: ids,
            columns: 3,
            addTitle: String(localized: "Add a Weight"),
            onAdd: presenter.onAddPressed,
            onDelete: { presenter.deleteWeights(at: IndexSet(integer: $0), weightIDs: ids) },
            before: { EmptyView() },
            tile: {
                let weight = presenter.bindingForWeight(id: $0, fallbackUnit: unit)
                KitTile(title: GymEquipmentFormat.weight(weight.wrappedValue.baseWeight, weight.wrappedValue.unit), isHere: weight.isActive)
             },
            after: {
                PlateRows(title: String(localized: "Collars"), note: String(localized: "Two collars are added to the bar's weight.")) {
                    NumberRow(name: String(localized: "Each collar"), value: $presenter.collarWeight, unit: unit.abbreviation)
                }
             }
        )
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }
}

extension CoreBuilder {

    func editLoadableBarView(router: AnyRouter, loadableBar: Binding<LoadableBars>) -> some View {
        EditLoadableBarView(
            presenter: EditLoadableBarPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                loadableBarBinding: loadableBar
            )
        )
    }
}

extension CoreRouter {

    func showEditLoadableBarView(loadableBar: Binding<LoadableBars>) {
        // Pushed inside the Profile sheet: browsing a list is a push, and only the Add form above it
        // is a sheet, so at most one modal sits over Profile.
        router.showScreen(.push) { router in
            builder.editLoadableBarView(router: router, loadableBar: loadableBar)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let loadableBar = LoadableBars.mock
    return RouterView { router in
        builder.editLoadableBarView(router: router, loadableBar: Binding.constant(loadableBar))
    }

}
