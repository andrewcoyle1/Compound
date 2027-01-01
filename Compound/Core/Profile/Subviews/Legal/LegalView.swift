import SwiftUI

struct LegalDelegate {

}

struct LegalView: View {

    @State var presenter: LegalPresenter
    let delegate: LegalDelegate

    @Environment(\.openURL) private var openURL

    /// Each document opens in the browser.
    var body: some View {
        PlanPage(title: String(localized: "Legal"), subtitle: "") {
            PlateRows(title: String(localized: "Agreements")) {
                ForEach(LegalDocument.allCases) { document in
                    if let url = document.url {
                        TapRow(title: document.title) {
                            presenter.onDocumentPressed(document)
                            openURL(url)
                        }
                        .accessibilityHint("Opens in your browser")
                    } else {
                        ValueRow(name: document.title, value: "")
                    }
                }
            }
            if LegalDocument.allCases.contains(where: { $0.url == nil }) {
                Text("The documents are not published yet.").plateFont(.detail).foregroundStyle(.inkSecondary)
            }
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }
}

extension CoreBuilder {

    func legalView(router: AnyRouter, delegate: LegalDelegate) -> some View {
        LegalView(
            presenter: LegalPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }

}

extension CoreRouter {

    func showLegalView(delegate: LegalDelegate) {
        router.showScreen(.push) { router in
            builder.legalView(router: router, delegate: delegate)
        }
    }

}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let delegate = LegalDelegate()

    return RouterView { router in
        builder.legalView(router: router, delegate: delegate)
    }

}
