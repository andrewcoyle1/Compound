import SwiftUI

struct LoggerFoodTilesDelegate { }

struct LoggerFoodTilesView: View {

    @State var presenter: LoggerFoodTilesPresenter
    let delegate: LoggerFoodTilesDelegate

    var body: some View {
        PlanPage(title: String(localized: "Logger Food Tiles"), subtitle: "") {
            PlateGrid {
                SwitchPlate(title: String(localized: "Show Food Image"), detail: String(localized: "Display food image in search result rows"), isOn: $presenter.showFoodImageInLogger)
                SwitchPlate(title: String(localized: "Show Calories"), detail: String(localized: "Display calorie count in search result rows"), isOn: $presenter.showCaloriesInLogger)
                SwitchPlate(title: String(localized: "Show Macros"), detail: String(localized: "Display P/F/C macros in search result rows"), isOn: $presenter.showMacrosInLogger)
                SwitchPlate(title: String(localized: "Show Portion"), detail: String(localized: "Display portion size in search result rows"), isOn: $presenter.showPortionInLogger)
            }
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }
}

extension CoreBuilder {

    func loggerFoodTilesView(router: AnyRouter, delegate: LoggerFoodTilesDelegate) -> some View {
        LoggerFoodTilesView(
            presenter: LoggerFoodTilesPresenter(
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
    let delegate = LoggerFoodTilesDelegate()

    return RouterView { router in
        builder.loggerFoodTilesView(router: router, delegate: delegate)
    }
}
