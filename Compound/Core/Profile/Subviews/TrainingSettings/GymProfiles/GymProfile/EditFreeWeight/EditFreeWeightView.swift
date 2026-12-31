import SwiftUI

struct EditFreeWeightView: View {

    @State var presenter: EditFreeWeightPresenter

    var body: some View {
        let unit = presenter.selectedUnit
        let ids = presenter.filteredWeightIDs(for: unit).sorted { presenter.weightValue(for: $0) < presenter.weightValue(for: $1) }
        KitWeightsPage(
            title: presenter.freeWeight.name,
            unit: $presenter.selectedUnit,
            ids: ids,
            columns: presenter.freeWeight.isPlates ? 2 : 3,
            addTitle: String(localized: "Add a Weight"),
            onAdd: presenter.onAddPressed,
            onDelete: { presenter.deleteWeights(at: IndexSet(integer: $0), weightIDs: ids) },
            before: { EmptyView() },
            tile: {  weightTile($0, unit: unit)  },
            after: { EmptyView() }
        )
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    /// Plates run out: with two 20s the calculator must reach for the 15s.
    private func weightTile(_ id: String, unit: ExerciseWeightUnit) -> some View {
        let weight = presenter.bindingForWeight(id: id, fallbackUnit: unit)
        return KitTile(
            title: GymEquipmentFormat.weight(weight.wrappedValue.availableWeights, weight.wrappedValue.unit),
            colour: weight.wrappedValue.plateColour.map { Color(hex: $0) },
            isHere: weight.isActive
        ) {
            if presenter.freeWeight.isPlates {
                HStack(spacing: Spacing.xs) {
                    Text("How many").plateFont(.note).foregroundStyle(.inkSecondary).accessibilityHidden(true)
                    AutoSelectNumberField(prompt: String(localized: "No limit"), value: presenter.bindingForCount(id: id), alignment: .trailing)
                        .textFieldStyle(.plain)
                        .plateFont(.detailStrong)
                        .frame(minHeight: PlateMetrics.target)
                        .accessibilityLabel("How many")
                }
            }
        }
    }
}

extension CoreBuilder {

    func editFreeWeightView(router: AnyRouter, freeWeight: Binding<FreeWeights>) -> some View {
        EditFreeWeightView(
            presenter: EditFreeWeightPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                freeWeight: freeWeight
            )
        )
    }

}

extension CoreRouter {

    func showEditFreeWeightView(freeWeight: Binding<FreeWeights>) {
        // Pushed inside the Profile sheet: browsing a list is a push, and only the Add form above it
        // is a sheet, so at most one modal sits over Profile.
        router.showScreen(.push) { router in
            builder.editFreeWeightView(router: router, freeWeight: freeWeight)
        }
    }

}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let freeWeight = FreeWeights.mock
    return RouterView { router in
        builder.editFreeWeightView(router: router, freeWeight: Binding.constant(freeWeight))
    }

}
