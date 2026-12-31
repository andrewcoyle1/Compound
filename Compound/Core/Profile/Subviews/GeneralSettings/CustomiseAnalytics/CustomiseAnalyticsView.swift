import SwiftUI

struct CustomiseAnalyticsDelegate {
    
}

struct CustomiseAnalyticsView: View {
    
    @State var presenter: CustomiseAnalyticsPresenter
    let delegate: CustomiseAnalyticsDelegate
    
    var body: some View {
        PlanPage(title: String(localized: "What Progress Shows"), subtitle: "") {
            PlateGrid {
                ForEach(presenter.sections) { section in
                    SwitchPlate(title: section.title, detail: "", isOn: visibility(for: section))
                        .disabled(!presenter.canHide(section))
                }
            }
            Text("Turn a section off to keep its figures off the Progress tab. They stay under Everything You Track.")
                .plateFont(.note)
                .foregroundStyle(.inkSecondary)
            if presenter.hiddenCount > 0 {
                Button("Show All Sections") { presenter.onShowAllPressed() }.buttonStyle(.plateQuietWide)
            }
            SwitchPlate(title: String(localized: "My Weight"), detail: String(localized: "the figure, here and in your plan"), isOn: $presenter.isWeightShown)
        }
        .onAppear {
            presenter.onViewAppear()
        }
        .onDisappear {
            presenter.onViewDisappear()
        }
    }

    /// The toggle reads and writes through the presenter rather than binding to the model, so the
    /// save fires on every change.
    private func visibility(for section: AnalyticsSection) -> Binding<Bool> {
        Binding(
            get: { presenter.isVisible(section) },
            set: { presenter.setVisible($0, for: section) }
        )
    }
}

extension CoreBuilder {
    
    func customiseAnalyticsView(router: AnyRouter, delegate: CustomiseAnalyticsDelegate) -> some View {
        CustomiseAnalyticsView(
            presenter: CustomiseAnalyticsPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }
    
}

extension CoreRouter {
    
    func showCustomiseAnalyticsView(delegate: CustomiseAnalyticsDelegate) {
        router.showScreen(.push) { router in
            builder.customiseAnalyticsView(router: router, delegate: delegate)
        }
    }
    
}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let delegate = CustomiseAnalyticsDelegate()
    
    return RouterView { router in
        builder.customiseAnalyticsView(router: router, delegate: delegate)
    }
    
}
