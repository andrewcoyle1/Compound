//
//  NutritionLibraryPickerPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 26/10/2025.
//

import SwiftUI

@Observable
@MainActor
class NutritionLibraryPickerPresenter {
    private let interactor: NutritionLibraryPickerInteractor
    private let router: NutritionLibraryPickerRouter

    private(set) var mode: NutritionPickerMode

    init(
        interactor: NutritionLibraryPickerInteractor,
        router: NutritionLibraryPickerRouter,
        mode: NutritionPickerMode
    ) {
        self.mode = mode
        self.interactor = interactor
        self.router = router
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    func onModePressed(_ mode: NutritionPickerMode) {
        guard mode != self.mode else { return }
        interactor.playHaptic(option: .selection)
        self.mode = mode
        interactor.trackEvent(event: Event.tabSelected(mode: mode))
    }
    
    func dismissScreen() {
        router.dismissScreen()
    }
}

extension NutritionLibraryPickerPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case tabSelected(mode: NutritionPickerMode)

        var eventName: String {
            switch self {
            case .onAppear:     return "NutritionLibraryPickerView_Appear"
            case .onDisappear:  return "NutritionLibraryPickerView_Disappear"
            case .tabSelected:  return "NutritionLibraryPickerView_Tab_Selected"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .tabSelected(mode: let mode):
                return ["tab": mode.rawValue]
            default:
                return nil
            }
        }

        var type: LogType {
            .analytic
        }
    }
}

enum NutritionPickerMode: String, CaseIterable, DataSyncModelProtocol {
    
    var id: String { self.rawValue }
    
    case library
    case quickAdd
    
    var title: String {
        switch self {
        case .quickAdd: return String(localized: "Quick Add")
        case .library: return String(localized: "Library")
        }
    }
    
    var systemName: String {
        switch self {
        case .quickAdd: return "hare"
        case .library: return Symbol.library
        }
    }
}
