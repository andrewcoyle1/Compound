import SwiftUI

struct TimelineFoodTilesDelegate { }

struct TimelineFoodTilesView: View {

    @State var presenter: TimelineFoodTilesPresenter
    let delegate: TimelineFoodTilesDelegate

    var body: some View {
        PlanPage(title: String(localized: "Timeline Food Tiles"), subtitle: "") {
            PlateGrid {
                SwitchPlate(title: String(localized: "Show Calories"), detail: String(localized: "Display calorie count in timeline rows"), isOn: $presenter.showCaloriesInTimeline)
                SwitchPlate(title: String(localized: "Show Macros"), detail: String(localized: "Display P/F/C macros in timeline rows"), isOn: $presenter.showMacrosInTimeline)
            }
        }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }
}

extension CoreBuilder {

    func timelineFoodTilesView(router: AnyRouter, delegate: TimelineFoodTilesDelegate) -> some View {
        TimelineFoodTilesView(
            presenter: TimelineFoodTilesPresenter(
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
    let delegate = TimelineFoodTilesDelegate()

    return RouterView { router in
        builder.timelineFoodTilesView(router: router, delegate: delegate)
    }
}
