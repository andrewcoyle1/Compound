import SwiftUI

struct LicencesDelegate {

}

struct LicencesView: View {

    @State var presenter: LicencesPresenter
    let delegate: LicencesDelegate

    @Environment(\.openURL) private var openURL

    var body: some View {
        PlanPage(title: String(localized: "Licenses"), subtitle: "") {
            Text("Compound is built on the open-source packages below. Thank you to everyone who maintains them.")
                .plateFont(.detail)
                .foregroundStyle(.inkSecondary)
            ForEach(presenter.groups, id: \.licence) { group in
                PlateRows(title: group.licence) {
                    ForEach(group.packages) { row(for: $0) }
                }
            }
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    @ViewBuilder
    private func row(for package: Licence) -> some View {
        if let url = package.repositoryURL {
            TapRow(title: package.name, detail: package.owner) { openURL(url) }
                .accessibilityHint("Opens in your browser")
        } else {
            ValueRow(name: package.name, detail: package.owner, value: "")
        }
    }
}

extension CoreBuilder {

    func licencesView(router: AnyRouter, delegate: LicencesDelegate) -> some View {
        LicencesView(
            presenter: LicencesPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }

}

extension CoreRouter {

    func showLicencesView(delegate: LicencesDelegate) {
        // Pushed inside About, not a cover over two sheets.
        router.showScreen(.push) { router in
            builder.licencesView(router: router, delegate: delegate)
        }
    }

}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let delegate = LicencesDelegate()

    return RouterView { router in
        builder.licencesView(router: router, delegate: delegate)
    }

}
