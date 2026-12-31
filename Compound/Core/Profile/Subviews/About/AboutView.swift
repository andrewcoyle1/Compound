import SwiftUI

struct AboutDelegate {
    var eventParameters: [String: Any]? {
        nil
    }
}

struct AboutView: View {

    @State var presenter: AboutPresenter
    let delegate: AboutDelegate

    var body: some View {
        PlanPage(title: String(localized: "About Compound"), subtitle: "") {
            StageTitle(title: "Compound")
            Text("Your training and nutrition platform. Every session builds on the last.")
                .plateFont(.body)
                .foregroundStyle(.inkSecondary)
            PlateRows {
                ValueRow(name: String(localized: "Version"), value: "\(presenter.appVersion) (\(presenter.appBuild))")
                TapRow(title: String(localized: "View Licenses")) { presenter.onLicencesPressed() }
            }
        }
        .onAppear { presenter.onViewAppear(delegate: delegate) }
        .onDisappear { presenter.onViewDisappear(delegate: delegate) }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    let delegate = AboutDelegate()

    return RouterView { router in
        builder.aboutView(router: router, delegate: delegate)
    }
}

extension CoreBuilder {

    func aboutView(router: AnyRouter, delegate: AboutDelegate) -> some View {
        AboutView(
            presenter: AboutPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }

}

extension CoreRouter {

    func showAboutView(delegate: AboutDelegate) {
        // Pushed inside the Profile sheet, like every other screen browsed from it.
        router.showScreen(.push) { router in
            builder.aboutView(router: router, delegate: delegate)
        }
    }

}
