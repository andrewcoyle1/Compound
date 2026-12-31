import SwiftUI

struct FoodLogSettingsDelegate {

}

struct FoodLogSettingsView: View {

    @State var presenter: FoodLogSettingsPresenter
    let delegate: FoodLogSettingsDelegate

    var body: some View {
        PlanPage(title: String(localized: "Food Log"), subtitle: "") {
            SettingSection(title: "In Your Day") {
                PlateGrid {
                    SwitchPlate(title: String(localized: "Food Timestamps"), detail: String(localized: "when you ate it"), isOn: $presenter.showsFoodTimestamps)
                    SwitchPlate(title: String(localized: "Calendar Week Banner"), detail: String(localized: "your week over the day"), isOn: $presenter.showCalendarWeekBanner)
                }
                SwitchPlate(title: String(localized: "Hide Food Details"), detail: String(localized: "a meal shows its name and no figures"), isOn: $presenter.hideFoodDetails)
                ChoiceRow(
                    title: String(localized: "Timeline Food Tiles"), detail: String(localized: "Customize how foods appear in your timeline"),
                    symbol: Symbol.food, isPicked: false
                ) {
                    presenter.onTimelineFoodTilesPressed()
                }
            }
            SettingSection(title: "When You Add Food") {
                PlateGrid {
                    SwitchPlate(title: String(localized: "Branded foods"), detail: String(localized: "from shops, when you search"), isOn: $presenter.showBrandedFoods)
                    SwitchPlate(title: String(localized: "Foods people added"), detail: String(localized: "from Open Food Facts, by its users"), isOn: $presenter.showOpenFoodFactsFoods)
                }
                SwitchPlate(title: String(localized: "Quick Add"), detail: String(localized: "Use default portion and skip the amount entry screen"), isOn: $presenter.quickAddEnabled)
                ChoiceRow(
                    title: String(localized: "Logger Food Tiles"), detail: String(localized: "Customize how foods appear in search"),
                    symbol: Symbol.search, isPicked: false
                ) {
                    presenter.onLoggerFoodTilesPressed()
                }
                ChoiceRow(
                    title: String(localized: "Logger Banner"), detail: String(localized: "Customize the top of your plate"),
                    symbol: Symbol.meal, isPicked: false
                ) {
                    presenter.onLoggedBannerPressed()
                }
                ChoiceRow(
                    title: String(localized: "Food Units"), detail: String(localized: "Grams, ounces and how big a cup is"),
                    symbol: Symbol.scaleWeight, isPicked: false
                ) {
                    presenter.onFoodUnitsPressed()
                }
            }
        }
        .onAppear {
            presenter.onViewAppear()
        }
        .onDisappear {
            presenter.onViewDisappear()
        }
    }
}

extension CoreBuilder {

    func foodLogSettingsView(router: AnyRouter, delegate: FoodLogSettingsDelegate) -> some View {
        FoodLogSettingsView(
            presenter: FoodLogSettingsPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }

}

extension CoreRouter {

    func showFoodLogSettingsView(delegate: FoodLogSettingsDelegate) {
        router.showScreen(.push) { router in
            builder.foodLogSettingsView(router: router, delegate: delegate)
        }
    }

}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let delegate = FoodLogSettingsDelegate()

    return RouterView { router in
        builder.foodLogSettingsView(router: router, delegate: delegate)
    }

}
