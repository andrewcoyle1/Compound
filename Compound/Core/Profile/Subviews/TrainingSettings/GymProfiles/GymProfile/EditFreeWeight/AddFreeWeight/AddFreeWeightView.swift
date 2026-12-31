import SwiftUI

struct AddFreeWeightDelegate {
    var freeWeight: Binding<FreeWeights>
    var unit: ExerciseWeightUnit
}

struct AddFreeWeightView: View {

    @State var presenter: AddFreeWeightPresenter

    private var count: Binding<Double?> {
        Binding(
            get: { presenter.freeWeightAvailable.count.map(Double.init) },
            set: { value in presenter.freeWeightAvailable.count = value.flatMap { Int(exactly: max($0, 0).rounded(.down)) } }
        )
    }

    var body: some View {
        KitAddSheet(
            detail: presenter.freeWeight.wrappedValue.name,
            message: presenter.validationMessage,
            onClose: presenter.onDismissPressed,
            onSave: presenter.onSavePressed
        ) {
            if presenter.freeWeight.wrappedValue.needsColour {
                EquipmentColourPicker(title: "Plate Color", colours: presenter.colours, selectedColour: presenter.selectedColour) {
                    presenter.onColourPressed(colour: $0)
                }
            }
            PlateRows {
                NumberRow(name: String(localized: "Weight"), value: $presenter.freeWeightAvailable.availableWeights.blankAtZero, unit: presenter.unit.abbreviation)
            }
            // Empty is no limit, which is what every plate meant before counts existed.
            if presenter.freeWeight.wrappedValue.isPlates {
                PlateRows(note: String(localized: "A bar takes plates in pairs, so a single plate only loads a one-sleeve machine.")) {
                    NumberRow(name: String(localized: "How many"), value: count, prompt: String(localized: "No limit"))
                }
            }
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }
}

extension CoreBuilder {

    func addFreeWeightView(router: AnyRouter, delegate: AddFreeWeightDelegate) -> some View {
        AddFreeWeightView(
            presenter: AddFreeWeightPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            )
        )
    }

}

extension CoreRouter {

    func showAddFreeWeightView(delegate: AddFreeWeightDelegate) {
        router.showScreen(.sheet) { router in
            builder.addFreeWeightView(router: router, delegate: delegate)
        }
    }

}

#Preview {
    @Previewable @State var freeWeight: FreeWeights = FreeWeights.mock
    let unit: ExerciseWeightUnit = .kilograms
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let delegate = AddFreeWeightDelegate(freeWeight: $freeWeight, unit: unit)

    return RouterView { router in
        builder.addFreeWeightView(router: router, delegate: delegate)
    }

}
