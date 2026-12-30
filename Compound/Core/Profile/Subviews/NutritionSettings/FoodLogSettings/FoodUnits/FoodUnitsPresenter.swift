//
//  FoodUnitsPresenter.swift
//  Compound
//

import SwiftUI

@MainActor
protocol FoodUnitsInteractor: GlobalInteractor { }

extension CoreInteractor: FoodUnitsInteractor { }

@Observable
@MainActor
class FoodUnitsPresenter {
    private let interactor: FoodUnitsInteractor
    private let defaults: UserDefaults
    private(set) var units: FoodUnits

    init(interactor: FoodUnitsInteractor, defaults: UserDefaults = .standard) {
        self.interactor = interactor
        self.defaults = defaults
        units = .saved(in: defaults)
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onSystemPressed(_ system: FoodUnits.System) {
        change { $0.system = system }
    }

    func onCupPressed(_ cup: FoodUnits.Cup) {
        change { $0.cup = cup }
    }

    private func change(_ change: (inout FoodUnits) -> Void) {
        // Read again: a food may have been remembered since.
        var changed = FoodUnits.saved(in: defaults)
        change(&changed)
        guard changed != units else { return }
        interactor.playHaptic(option: .selection)
        units = changed
        changed.save(in: defaults)
        interactor.trackEvent(event: Event.onChange(units: changed))
    }
}

extension FoodUnitsPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onChange(units: FoodUnits)

        var eventName: String {
            switch self {
            case .onAppear: "FoodUnitsView_Appear"
            case .onChange: "FoodUnitsView_Change"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear: nil
            case .onChange(let units): ["system": units.system.rawValue, "cup": units.cup.rawValue]
            }
        }

        var type: LogType { .analytic }
    }
}
