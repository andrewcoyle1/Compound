import SwiftUI

struct EditLoadableAccessoryView: View {

    @State var presenter: EditLoadableAccessoryPresenter

    var body: some View {
        SheetFrame {
            SheetTitle(title: presenter.loadableAccessory.name, detail: String(localized: "with nothing on it"))
            SegmentPills(options: ExerciseWeightUnit.allCases, selection: $presenter.loadableAccessory.unit) { $0.abbreviation }
            PlateRows {
                NumberRow(
                    name: String(localized: "Weight"),
                    value: $presenter.baseWeight.blankAtZero,
                    unit: presenter.loadableAccessory.unit.abbreviation
                )
            }
        }
        .footAction(String(localized: "Done"), symbol: Symbol.selected, action: presenter.onDismissPressed)
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }
}

extension CoreBuilder {

    func editLoadableAccessoryView(router: AnyRouter, loadableAccessory: Binding<LoadableAccessoryEquipment>) -> some View {
        EditLoadableAccessoryView(
            presenter: EditLoadableAccessoryPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                loadableAccessoryBinding: loadableAccessory
            )
        )
    }
}

extension CoreRouter {

    func showEditLoadableAccessoryView(loadableAccessory: Binding<LoadableAccessoryEquipment>) {
        router.showScreen(.sheet) { router in
            builder.editLoadableAccessoryView(router: router, loadableAccessory: loadableAccessory)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let loadableAccessory = LoadableAccessoryEquipment.mock
    return RouterView { router in
        builder.editLoadableAccessoryView(router: router, loadableAccessory: Binding.constant(loadableAccessory))
    }

}
