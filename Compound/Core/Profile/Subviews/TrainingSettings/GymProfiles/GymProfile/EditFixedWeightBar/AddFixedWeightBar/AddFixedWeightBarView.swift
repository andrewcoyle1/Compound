import SwiftUI

struct AddFixedWeightBarDelegate {
    var fixedWeightBar: Binding<FixedWeightBars>
    var unit: ExerciseWeightUnit
}

struct AddFixedWeightBarView: View {

    @State var presenter: AddFixedWeightBarPresenter

    var body: some View {
        KitAddSheet(
            detail: presenter.fixedWeightBar.wrappedValue.name,
            message: presenter.validationMessage,
            onClose: presenter.onDismissPressed,
            onSave: presenter.onSavePressed
        ) {
            PlateRows {
                NumberRow(name: String(localized: "Weight"), value: $presenter.fixedWeightBarBaseWeight.baseWeight.blankAtZero, unit: presenter.unit.abbreviation)
            }
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }
}

extension CoreBuilder {

    func addFixedWeightBarView(router: AnyRouter, delegate: AddFixedWeightBarDelegate) -> some View {
        AddFixedWeightBarView(
            presenter: AddFixedWeightBarPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            )
        )
    }

}

extension CoreRouter {

    func showAddFixedWeightBarView(delegate: AddFixedWeightBarDelegate) {
        router.showScreen(.sheet) { router in
            builder.addFixedWeightBarView(router: router, delegate: delegate)
        }
    }

}

#Preview {
    @Previewable @State var fixedWeightBar: FixedWeightBars = FixedWeightBars.mock
    let unit: ExerciseWeightUnit = .kilograms
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let delegate = AddFixedWeightBarDelegate(fixedWeightBar: $fixedWeightBar, unit: unit)

    return RouterView { router in
        builder.addFixedWeightBarView(router: router, delegate: delegate)
    }

}
