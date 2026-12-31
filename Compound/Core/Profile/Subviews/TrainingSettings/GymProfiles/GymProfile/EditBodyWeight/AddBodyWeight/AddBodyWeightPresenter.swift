import SwiftUI

@Observable
@MainActor
class AddBodyWeightPresenter {
    
    private let interactor: AddBodyWeightInteractor
    private let router: AddBodyWeightRouter
    
    var bodyWeight: Binding<BodyWeights>
    
    var bodyWeightAvailable: BodyWeightsAvailable
    let unit: ExerciseWeightUnit
        
    init(interactor: AddBodyWeightInteractor, router: AddBodyWeightRouter, delegate: AddBodyWeightDelegate) {
        self.interactor = interactor
        self.router = router
        self.bodyWeight = delegate.bodyWeight
        self.bodyWeightAvailable = BodyWeightsAvailable(
            id: UUID().uuidString,
            availableWeights: 0,
            unit: delegate.unit,
            isActive: true
        )
        self.unit = delegate.unit
    }
    
    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }
    
    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }
        
    func onDismissPressed() {
        router.dismissScreen()
    }
    
    /// Why the form cannot be saved yet, shown under the fields; nil when it can. Confirm stays
    /// disabled until then, rather than reporting the problem in an alert after the tap.
    var validationMessage: String? {
        guard bodyWeightAvailable.availableWeights > 0 else {
            return String(localized: "Enter a weight above zero.")
        }
        guard bodyWeight.wrappedValue.range.contains(where: {
            $0.availableWeights == bodyWeightAvailable.availableWeights && $0.unit == bodyWeightAvailable.unit
        }) == false else {
            return String(localized: "This weight is already added.")
        }
        return nil
    }

    func onSavePressed() {
        guard validationMessage == nil else { return }
        self.bodyWeight.wrappedValue.range.append(self.bodyWeightAvailable)
        router.dismissScreen()
    }
    
}

extension AddBodyWeightPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        
        var eventName: String {
            switch self {
            case .onAppear: return "AddBodyWeightView_Appear"
            case .onDisappear: return "AddBodyWeightView_Disappear"
            }
        }
        
        var parameters: [String: Any]? {
            switch self {
            default:
                return nil
            }
        }
        
        var type: LogType {
            switch self {
            default:
                return .analytic
            }
        }
    }
}
