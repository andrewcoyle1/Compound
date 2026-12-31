import SwiftUI

struct EditFixedWeightBarView: View {

    @State var presenter: EditFixedWeightBarPresenter

    var body: some View {
        let unit = presenter.selectedUnit
        let ids = presenter.filteredWeightIDs(for: unit).sorted { presenter.weightValue(for: $0) < presenter.weightValue(for: $1) }
        KitWeightsPage(
            title: presenter.fixedWeightBar.name,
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
            after: { EmptyView() }
        )
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }
}

extension CoreBuilder {

    func editFixedWeightBarView(router: AnyRouter, fixedWeightBar: Binding<FixedWeightBars>) -> some View {
        EditFixedWeightBarView(
            presenter: EditFixedWeightBarPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                fixedWeightBarBinding: fixedWeightBar
            )
        )
    }
}

extension CoreRouter {

    func showEditFixedWeightBarView(fixedWeightBar: Binding<FixedWeightBars>) {
        // Pushed inside the Profile sheet: browsing a list is a push, and only the Add form above it
        // is a sheet, so at most one modal sits over Profile.
        router.showScreen(.push) { router in
            builder.editFixedWeightBarView(router: router, fixedWeightBar: fixedWeightBar)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let fixedWeightBar = FixedWeightBars.mock
    return RouterView { router in
        builder.editFixedWeightBarView(router: router, fixedWeightBar: Binding.constant(fixedWeightBar))
    }

}
