import SwiftUI

struct AddBandDelegate {
    var band: Binding<Bands>
    var unit: ExerciseWeightUnit
}

struct AddBandView: View {

    @State var presenter: AddBandPresenter

    var body: some View {
        KitAddSheet(
            detail: presenter.band.wrappedValue.name,
            message: presenter.validationMessage,
            onClose: presenter.onDismissPressed,
            onSave: presenter.onSavePressed
        ) {
            EquipmentColourPicker(title: "Band Color", colours: presenter.colours, selectedColour: presenter.selectedColour) {
                presenter.onColourPressed(colour: $0)
            }
            TextPlate(title: "Label", text: $presenter.bandAvailable.name)
            PlateRows {
                NumberRow(name: String(localized: "Weight"), value: $presenter.bandAvailable.availableResistance.blankAtZero, unit: presenter.unit.abbreviation)
            }
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }
}

extension CoreBuilder {

    func addBandView(router: AnyRouter, delegate: AddBandDelegate) -> some View {
        AddBandView(
            presenter: AddBandPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            )
        )
    }

}

extension CoreRouter {

    func showAddBandView(delegate: AddBandDelegate) {
        router.showScreen(.sheet) { router in
            builder.addBandView(router: router, delegate: delegate)
        }
    }

}

#Preview {
    @Previewable @State var band: Bands = Bands.mock
    let unit: ExerciseWeightUnit = .kilograms
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let delegate = AddBandDelegate(band: $band, unit: unit)

    return RouterView { router in
        builder.addBandView(router: router, delegate: delegate)
    }

}
