import SwiftUI

struct LoggerBannerDelegate { }

struct LoggerBannerView: View {

    @State var presenter: LoggerBannerPresenter
    let delegate: LoggerBannerDelegate

    var body: some View {
        PlanPage(title: String(localized: "Logger Banner"), subtitle: "") {
            PlateGrid {
                SwitchPlate(title: String(localized: "Calories Ring"), detail: String(localized: "Show calorie ring in the logger banner"), isOn: $presenter.showCaloriesRing)
                SwitchPlate(title: String(localized: "Protein Ring"), detail: String(localized: "Show protein ring in the logger banner"), isOn: $presenter.showProteinRing)
                SwitchPlate(title: String(localized: "Fat Ring"), detail: String(localized: "Show fat ring in the logger banner"), isOn: $presenter.showFatRing)
                SwitchPlate(title: String(localized: "Carbs Ring"), detail: String(localized: "Show carbs ring in the logger banner"), isOn: $presenter.showCarbsRing)
            }
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }
}

extension CoreBuilder {

    func loggerBannerView(router: AnyRouter, delegate: LoggerBannerDelegate) -> some View {
        LoggerBannerView(
            presenter: LoggerBannerPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }

}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let delegate = LoggerBannerDelegate()

    return RouterView { router in
        builder.loggerBannerView(router: router, delegate: delegate)
    }
}
