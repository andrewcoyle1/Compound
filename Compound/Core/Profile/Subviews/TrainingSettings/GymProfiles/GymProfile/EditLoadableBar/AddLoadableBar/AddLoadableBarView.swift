import SwiftUI

struct AddLoadableBarDelegate {
    var loadableBar: Binding<LoadableBars>
    var unit: ExerciseWeightUnit
}

struct AddLoadableBarView: View {

    @State var presenter: AddLoadableBarPresenter

    var body: some View {
        KitAddSheet(
            detail: presenter.loadableBar.wrappedValue.name,
            message: presenter.validationMessage,
            onClose: presenter.onDismissPressed,
            onSave: presenter.onSavePressed
        ) {
            PlateRows {
                NumberRow(name: String(localized: "Weight"), value: $presenter.loadableBarBaseWeight.baseWeight.blankAtZero, unit: presenter.unit.abbreviation)
            }
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }
}

extension CoreBuilder {

    func addLoadableBarView(router: AnyRouter, delegate: AddLoadableBarDelegate) -> some View {
        AddLoadableBarView(
            presenter: AddLoadableBarPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            )
        )
    }

}

extension CoreRouter {

    func showAddLoadableBarView(delegate: AddLoadableBarDelegate) {
        router.showScreen(.sheet) { router in
            builder.addLoadableBarView(router: router, delegate: delegate)
        }
    }

}

#Preview {
    @Previewable @State var loadableBar: LoadableBars = LoadableBars.mock
    let unit: ExerciseWeightUnit = .kilograms
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let delegate = AddLoadableBarDelegate(loadableBar: $loadableBar, unit: unit)

    return RouterView { router in
        builder.addLoadableBarView(router: router, delegate: delegate)
    }

}
