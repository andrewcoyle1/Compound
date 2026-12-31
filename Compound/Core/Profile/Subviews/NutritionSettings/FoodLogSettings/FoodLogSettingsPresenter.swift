import SwiftUI

@Observable
@MainActor
class FoodLogSettingsPresenter {

    private let interactor: FoodLogSettingsInteractor
    private let router: FoodLogSettingsRouter

    private var settings: FoodLogSettings

    var showsFoodTimestamps: Bool {
        get { settings.showsFoodTimestamps }
        set { settings.showsFoodTimestamps = newValue; save() }
    }

    var showCalendarWeekBanner: Bool {
        get { settings.showCalendarWeekBanner }
        set { settings.showCalendarWeekBanner = newValue; save() }
    }

    var hideFoodDetails: Bool {
        get { settings.hideFoodDetails }
        set { settings.hideFoodDetails = newValue; save() }
    }

    var premove: Bool {
        get { settings.premove }
        set { settings.premove = newValue; save() }
    }

    var showBrandedFoods: Bool {
        get { settings.showBrandedFoods }
        set { settings.showBrandedFoods = newValue; save() }
    }

    var showOpenFoodFactsFoods: Bool {
        get { settings.showOpenFoodFactsFoods }
        set { settings.showOpenFoodFactsFoods = newValue; save() }
    }

    var quickAddEnabled: Bool {
        get { settings.quickAddEnabled }
        set { settings.quickAddEnabled = newValue; save() }
    }

    init(interactor: FoodLogSettingsInteractor, router: FoodLogSettingsRouter) {
        self.interactor = interactor
        self.router = router
        self.settings = interactor.foodLogSettings
    }

    private func save() {
        Task {
            interactor.trackEvent(event: Event.saveStart)
            do {
                try await interactor.saveFoodLogSettings(settings)
                interactor.trackEvent(event: Event.saveSuccess)
            } catch {
                interactor.trackEvent(event: Event.saveFail(error: error))
                router.showSimpleAlert(title: String(localized: "Unable to Save Settings"), subtitle: String(localized: "Please try again."))
            }
        }
    }

    func onViewAppear() {
        // Four of this screen's rows push a sub-screen that edits the *same* settings document and
        // saves it. Coming back, the snapshot taken when this screen was first pushed is out of
        // date, so the next toggle here would save it and undo whatever was changed in there.
        // Re-reading on every appear — including the pop back from a sub-screen — keeps the two in
        // step. The same is true of the favourite food and recipe ids, which are written from the
        // nutrition tab and live in this document too.
        settings = interactor.foodLogSettings
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    func onLoggedBannerPressed() {
        router.showLoggerBannerView(delegate: LoggerBannerDelegate())
    }

    func onTimelineFoodTilesPressed() {
        router.showTimelineFoodTilesView(delegate: TimelineFoodTilesDelegate())
    }

    func onLoggerFoodTilesPressed() {
        router.showLoggerFoodTilesView(delegate: LoggerFoodTilesDelegate())
    }

    func onFoodUnitsPressed() {
        router.showFoodUnitsView()
    }
}

extension FoodLogSettingsPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case saveStart
        case saveSuccess
        case saveFail(error: Error)

        var eventName: String {
            switch self {
            case .saveStart: return "FoodLogSettingsView_Save_Start"
            case .saveSuccess: return "FoodLogSettingsView_Save_Success"
            case .saveFail: return "FoodLogSettingsView_Save_Fail"
            case .onAppear: return "FoodLogSettingsView_Appear"
            case .onDisappear: return "FoodLogSettingsView_Disappear"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .saveFail(error: let error): return error.eventParameters
            default:
                return nil
            }
        }

        var type: LogType {
            switch self {
            case .saveFail: return .severe
            default:
                return .analytic
            }
        }
    }
}
