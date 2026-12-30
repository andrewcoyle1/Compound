import SwiftUI

struct RackMachinesDelegate {
    let host: GymProfilePresenter
    /// The machine that was added, once this page has closed: its own page opens next.
    let onAdded: (EquipmentKind, String) -> Void
}

/// A kind of machine to pick by its picture.
struct MachineChoice: Identifiable, Equatable {
    let ref: EquipmentRef
    let name: String
    let imageName: String?
    /// The gym has one already.
    let isHere: Bool

    var id: String { ref.id }
}

@Observable
@MainActor
class RackMachinesPresenter {

    private let interactor: GymRackInteractor
    private let router: GymRackRouter
    private let delegate: RackMachinesDelegate
    private let art: MachineArt

    var searchText = ""
    private(set) var pickedId: String?

    init(interactor: GymRackInteractor, router: GymRackRouter, delegate: RackMachinesDelegate) {
        self.interactor = interactor
        self.router = router
        self.delegate = delegate
        art = MachineArt(exercises: interactor.allExercises)
    }

    private var gym: GymProfileModel { delegate.host.gymProfile }

    /// Every machine the catalogue has. Those the gym lacks come first, then those with a picture.
    var choices: [MachineChoice] {
        let all = choices(CableMachine.catalogue, in: gym.cableMachines)
            + choices(PinLoadedMachine.catalogue, in: gym.pinLoadedMachines)
            + choices(PlateLoadedMachine.catalogue, in: gym.plateLoadedMachines)
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return all
            .filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || trains($0.ref, query) }
            .sorted { first, second in
                if first.isHere != second.isHere { return second.isHere }
                if (first.imageName == nil) != (second.imageName == nil) { return first.imageName != nil }
                return first.name.localizedCaseInsensitiveCompare(second.name) == .orderedAscending
            }
    }

    private func choices<Machine: CustomizableMachine>(_ catalogue: [Machine], in owned: [Machine]) -> [MachineChoice] {
        let here = Set(owned.filter(\.isActive).map(\.typeId))
        return catalogue.map {
            MachineChoice(ref: $0.equipmentRef, name: $0.name, imageName: $0.imageName ?? art.image(for: $0.equipmentRef), isHere: here.contains($0.id))
        }
    }

    /// Found by a muscle it trains, or an exercise done on it.
    private func trains(_ ref: EquipmentRef, _ query: String) -> Bool {
        exercises(on: ref).contains { exercise in
            exercise.name.localizedCaseInsensitiveContains(query)
                || exercise.mainMuscles.contains { $0.name.localizedCaseInsensitiveContains(query) }
        }
    }

    private func exercises(on ref: EquipmentRef) -> [ExerciseModel] {
        interactor.allExercises.filter { $0.equipmentVariations.contains { $0.resistanceEquipment.contains(ref) } }
    }

    var picked: MachineChoice? { choices.first { $0.id == pickedId } }

    /// "3 exercises use it: Lat Pulldown, Pullover, Pushdown".
    var pickedExercises: [String] { picked.map { exercises(on: $0.ref).map(\.name) } ?? [] }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        delegate.host.onAppInactive()
    }

    func onPressed(_ choice: MachineChoice) {
        interactor.playHaptic(option: .selection)
        pickedId = pickedId == choice.id ? nil : choice.id
    }

    /// The catalogue's own is switched on when the gym has none; otherwise it is a second one.
    func onAddPressed() {
        guard let picked else { return }
        let ref = picked.ref
        guard let id = delegate.host.gymProfile.switchOnMachine(ref) ?? addSecond(picked) else { return }
        finish(ref.kind, id: id)
    }

    private func addSecond(_ choice: MachineChoice) -> String? {
        let taken = Set(gym.allEquipment.map(\.name))
        let name = GymProfileModel.nextFreeName(after: choice.name, taken: taken)
        return delegate.host.gymProfile.addMachine(kind: choice.ref.kind, name: name, worksAs: choice.ref.equipmentId)
    }

    /// Named by hand.
    func onNonePressed() {
        router.showAddGymMachineView(delegate: AddGymMachineDelegate { [weak self] draft in
            guard let self, let id = self.delegate.host.gymProfile.addMachine(kind: draft.kind, name: draft.name, worksAs: draft.worksAs) else { return }
            finish(draft.kind, id: id)
        })
    }

    private func finish(_ kind: EquipmentKind, id: String) {
        interactor.trackEvent(event: Event.added)
        interactor.playHaptic(option: .success)
        delegate.onAdded(kind, id)
        router.dismissScreen()
    }
}

extension GymProfileModel {
    /// Switches on the catalogue's machine of this type if the gym has none, and returns its id.
    mutating func switchOnMachine(_ ref: EquipmentRef) -> String? {
        switch ref.kind {
        case .cableMachine: switchOn(ref.equipmentId, in: \.cableMachines)
        case .pinLoadedMachine: switchOn(ref.equipmentId, in: \.pinLoadedMachines)
        case .plateLoadedMachine: switchOn(ref.equipmentId, in: \.plateLoadedMachines)
        default: nil
        }
    }

    private mutating func switchOn<Machine: CustomizableMachine>(
        _ type: String,
        in list: WritableKeyPath<GymProfileModel, [Machine]>
    ) -> String? {
        guard !self[keyPath: list].contains(where: { $0.typeId == type && $0.isActive }),
              let index = self[keyPath: list].firstIndex(where: { $0.typeId == type }) else { return nil }
        self[keyPath: list][index].isActive = true
        return self[keyPath: list][index].id
    }
}

extension RackMachinesPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case added

        var eventName: String {
            switch self {
            case .onAppear: "RackMachinesView_Appear"
            case .added: "RackMachinesView_Added"
            }
        }

        var parameters: [String: Any]? { nil }
        var type: LogType { .analytic }
    }
}
