import SwiftUI

struct EditBandView: View {

    @State var presenter: EditBandPresenter

    var body: some View {
        let unit = presenter.selectedUnit
        let ids = presenter.filteredWeightIDs(for: unit).sorted { presenter.weightValue(for: $0) < presenter.weightValue(for: $1) }
        KitWeightsPage(
            title: presenter.band.name,
            unit: $presenter.selectedUnit,
            ids: ids,
            addTitle: String(localized: "Add a Band"),
            onAdd: presenter.onAddPressed,
            onDelete: { presenter.deleteWeights(at: IndexSet(integer: $0), weightIDs: ids) },
            before: { EmptyView() },
            tile: {
                let band = presenter.bindingForWeight(id: $0, fallbackUnit: unit)
                KitTile(
                    title: band.wrappedValue.name,
                    detail: String(localized: "Up to \(GymEquipmentFormat.weight(band.wrappedValue.availableResistance, band.wrappedValue.unit))"),
                    colour: Color(hex: band.wrappedValue.bandColour),
                    isHere: band.isActive
                )
             },
            after: { EmptyView() }
        )
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }
}

extension CoreBuilder {

    func editBandView(router: AnyRouter, band: Binding<Bands>) -> some View {
        EditBandView(
            presenter: EditBandPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                bandBinding: band
            )
        )
    }
}

extension CoreRouter {

    func showEditBandView(band: Binding<Bands>) {
        // Pushed inside the Profile sheet: browsing a list is a push, and only the Add form above it
        // is a sheet, so at most one modal sits over Profile.
        router.showScreen(.push) { router in
            builder.editBandView(router: router, band: band)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let band = Bands.mock
    return RouterView { router in
        builder.editBandView(router: router, band: Binding.constant(band))
    }

}
