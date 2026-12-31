import SwiftUI

struct CreateGymProfileDelegate {
    let onComplete: (() -> Void)?
    var eventParameters: [String: Any]? {
        nil
    }

    init(onComplete: (() -> Void)? = nil) {
        self.onComplete = onComplete
    }
}

struct CreateGymProfileView: View {

    @State var presenter: CreateGymProfilePresenter
    let delegate: CreateGymProfileDelegate
    @FocusState private var isNameFocused: Bool

    var body: some View {
        PlanPage(title: String(localized: "Create Gym Profile"), subtitle: "") {
            Text("What would you like to name this gym?").plateFont(.title).accessibilityAddTraits(.isHeader)
            TextField("Name", text: $presenter.gymProfileName)
                .plateFont(.plateTitle)
                .focused($isNameFocused)
                .submitLabel(.continue)
                .onSubmit {
                    guard presenter.canSave else { return }
                    presenter.onContinuePressed(oldDelegate: delegate)
                }
                .padding(PlateMetrics.padding)
                .frame(minHeight: PlateMetrics.actionWide)
                .plateSurface(isRinged: isNameFocused)
        }
        .footActions {
            Button("Continue") { presenter.onContinuePressed(oldDelegate: delegate) }
                .buttonStyle(.platePrimaryWide)
                .disabled(!presenter.canSave)
        }
        .onAppear {
            presenter.onViewAppear(delegate: delegate)
            isNameFocused = true
        }
        .onDisappear { presenter.onViewDisappear(delegate: delegate) }
    }
}

extension CoreBuilder {

    func createGymProfileView(router: AnyRouter, delegate: CreateGymProfileDelegate) -> some View {
        CreateGymProfileView(
            presenter: CreateGymProfilePresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }

}

extension CoreRouter {

    func showCreateGymProfileView(delegate: CreateGymProfileDelegate) {
        router.showScreen(.push) { router in
            builder.createGymProfileView(router: router, delegate: delegate)
        }
    }

}
