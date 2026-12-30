import SwiftUI

@Observable
@MainActor
class EditPlateLoadedMachinePresenter {
    
    private let interactor: EditPlateLoadedMachineInteractor
    private let router: EditPlateLoadedMachineRouter
    
    private let plateLoadedMachineBinding: Binding<PlateLoadedMachine>
    private let originalName: String
    let imageName: String?
    var typing: KeypadEntry?
    
    init(interactor: EditPlateLoadedMachineInteractor, router: EditPlateLoadedMachineRouter, plateLoadedMachineBinding: Binding<PlateLoadedMachine>) {
        self.interactor = interactor
        self.router = router
        self.plateLoadedMachineBinding = plateLoadedMachineBinding
        self.originalName = plateLoadedMachineBinding.wrappedValue.name
        let ref = plateLoadedMachineBinding.wrappedValue.equipmentRef
        self.imageName = plateLoadedMachineBinding.wrappedValue.imageName ?? MachineArt(exercises: interactor.allExercises).image(for: ref)
    }
    
    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }
    
    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
        // A machine left without a name keeps the one it had.
        if plateLoadedMachine.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            plateLoadedMachine.name = originalName
        }
    }

    var plateLoadedMachine: PlateLoadedMachine {
        get { plateLoadedMachineBinding.wrappedValue }
        set { plateLoadedMachineBinding.wrappedValue = newValue }
    }

    /// Only a duplicate or the user's own machine can be renamed.
    var isCustom: Bool { plateLoadedMachine.isCustom }
    
    // MARK: - What it weighs empty

    var scale: RulerScale {
        plateLoadedMachine.unit == .kilograms
            ? RulerScale(range: 0...150, step: 0.5, marksPerNumber: 2)
            : RulerScale(range: 0...300, step: 1, marksPerNumber: 5)
    }

    func onFigurePressed() {
        interactor.playHaptic(option: .selection)
        typing = typing == nil ? KeypadEntry(plateLoadedMachine.baseWeight, fractionDigits: 2, wholeDigits: 3) : nil
    }

    func onTyped(_ entry: KeypadEntry) {
        typing = entry
        plateLoadedMachine.baseWeight = entry.value
    }

    func onDismissPressed() {
        router.dismissScreen()
    }
}

extension EditPlateLoadedMachinePresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        
        var eventName: String {
            switch self {
            case .onAppear: return "EditPlateLoadedMachineView_Appear"
            case .onDisappear: return "EditPlateLoadedMachineView_Disappear"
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
