import SwiftUI

struct EditBodyWeightView: View {

    @State var presenter: EditBodyWeightPresenter

    var body: some View {
        let unit = presenter.selectedUnit
        let ids = presenter.filteredWeightIDs(for: unit).sorted { presenter.weightValue(for: $0) < presenter.weightValue(for: $1) }
        KitWeightsPage(
            title: presenter.bodyWeight.name,
            unit: $presenter.selectedUnit,
            ids: ids,
            addTitle: String(localized: "Add a Weight"),
            onAdd: presenter.onAddPressed,
            onDelete: { presenter.deleteWeights(at: IndexSet(integer: $0), weightIDs: ids) },
            before: { EmptyView() },
            tile: {
                let weight = presenter.bindingForWeight(id: $0, fallbackUnit: unit)
                KitTile(title: GymEquipmentFormat.weight(weight.wrappedValue.availableWeights, weight.wrappedValue.unit), colour: weight.wrappedValue.plateColour.map { Color(hex: $0) }, isHere: weight.isActive)
             },
            after: { EmptyView() }
        )
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }
}

extension CoreBuilder {

    func editBodyWeightView(router: AnyRouter, bodyWeight: Binding<BodyWeights>) -> some View {
        EditBodyWeightView(
            presenter: EditBodyWeightPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                bodyWeight: bodyWeight
            )
        )
    }

}

extension CoreRouter {

    func showEditBodyWeightView(bodyWeight: Binding<BodyWeights>) {
        // Pushed inside the Profile sheet: browsing a list is a push, and only the Add form above it
        // is a sheet, so at most one modal sits over Profile.
        router.showScreen(.push) { router in
            builder.editBodyWeightView(router: router, bodyWeight: bodyWeight)
        }
    }

}

#Preview {
    @Previewable @State var bodyWeight: BodyWeights = BodyWeights.mock
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))

    return RouterView { router in
        builder.editBodyWeightView(router: router, bodyWeight: $bodyWeight)
    }

}
