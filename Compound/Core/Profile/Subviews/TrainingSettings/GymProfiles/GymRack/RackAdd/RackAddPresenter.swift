import SwiftUI

struct RackAddDelegate {
    let host: GymProfilePresenter
    let kind: RackKind
}

@Observable
@MainActor
class RackAddPresenter {

    private let interactor: GymRackInteractor
    private let router: GymRackRouter
    private let host: GymProfilePresenter

    private(set) var kind: RackKind
    private(set) var weight: Double
    private(set) var unit: ExerciseWeightUnit
    private(set) var barTypeId = GymProfileModel.barbellTypeId
    private(set) var colour: Color = .green
    /// The weights being picked from a rack of dumbbells; `nil` for one at a time.
    private(set) var picked: Set<Double>?
    var typing: KeypadEntry?

    init(interactor: GymRackInteractor, router: GymRackRouter, delegate: RackAddDelegate) {
        self.interactor = interactor
        self.router = router
        host = delegate.host
        kind = delegate.kind
        let unit = interactor.rackUnit
        self.unit = unit
        weight = Self.start(delegate.kind, unit)
    }

    // MARK: - What it is

    var gymName: String { host.gymProfile.name }

    var draft: RackDraft {
        RackDraft(
            kind: kind,
            weight: weight,
            unit: unit,
            barTypeId: barTypeId,
            name: kind == .band ? String(localized: "\(RackColour.name(of: colour)) Band") : nil,
            colour: storedColour
        )
    }

    private var storedColour: String? {
        switch kind {
        case .plate: RackColour.ofPlate(weight, unit: unit).asHex()
        case .band: colour.asHex()
        case .bar, .dumbbell: nil
        }
    }

    /// The bars there are, the plain one first.
    var barTypes: [String] {
        let types = host.gymProfile.loadableBars.map(\.id)
        return types.filter { $0 == GymProfileModel.barbellTypeId } + types.filter { $0 != GymProfileModel.barbellTypeId }
    }

    func barName(_ id: String) -> String {
        host.gymProfile.loadableBars.first { $0.id == id }?.name ?? ""
    }

    var kilograms: Double { UnitConversion.convertWeightToKg(weight, from: unit) }

    /// The heaviest of its kind there usually is, which is drawn full size.
    var heaviest: Double {
        let top = switch kind {
        case .plate: 25.0
        case .bar: 20.0
        case .dumbbell: 40.0
        case .band: 50.0
        }
        return max(top, kilograms)
    }

    var scale: RulerScale {
        switch (kind, unit) {
        case (.plate, _): RulerScale(range: 0.25...100, step: 0.25, marksPerNumber: 2)
        case (.bar, .kilograms): RulerScale(range: 0.5...70, step: 0.5, marksPerNumber: 2)
        case (.dumbbell, .kilograms): RulerScale(range: 0.5...100, step: 0.5, marksPerNumber: 2)
        default: RulerScale(range: 1...250, step: 1, marksPerNumber: 5)
        }
    }

    // MARK: - What to know about it

    var isRepeat: Bool { host.gymProfile.rackItem(like: draft) != nil }

    /// Ten times too much for what it is: a zero too many.
    var slip: Double? {
        let most = switch kind {
        case .plate: 60.0
        case .bar: 75.0
        case .dumbbell: 110.0
        case .band: 130.0
        }
        return kilograms > most ? weight / 10 : nil
    }

    /// What a new plate does for a bar: the smallest step before and after, when it gets smaller.
    var steps: (now: Double, before: Double)? {
        guard kind == .plate, let before = host.gymProfile.smallestBarStep(unit: unit) else { return nil }
        var gym = host.gymProfile
        gym.putOnRack(draft)
        guard let now = gym.smallestBarStep(unit: unit), now < before - WeightStep.epsilon else { return nil }
        return (now, before)
    }

    /// Marked in the other unit than the gym's own.
    var isOtherUnit: Bool { unit != interactor.rackUnit && !host.gymProfile.rack(kind, unit: unit).allSatisfy { $0.unit == unit } }

    var canAdd: Bool {
        if let picked { return !picked.isEmpty }
        return weight > 0 && !isRepeat
    }

    // MARK: - Changing it

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        host.onAppInactive()
    }

    func onKindPicked(_ kind: RackKind) {
        guard kind != self.kind else { return }
        self.kind = kind
        reset()
    }

    func onUnitPicked(_ unit: ExerciseWeightUnit) {
        guard unit != self.unit else { return }
        self.unit = unit
        reset()
    }

    /// A number means something else on another thing, so it starts again on a usual one.
    private func reset() {
        weight = Self.start(kind, unit)
        typing = nil
        if picked != nil { picked = kind == .dumbbell ? [] : nil }
    }

    func onWeightChanged(_ weight: Double) {
        self.weight = weight
    }

    func onBarPicked(_ id: String) { barTypeId = id }

    func onColourPicked(_ colour: Color) {
        interactor.playHaptic(option: .selection)
        self.colour = colour
    }

    func onFigurePressed() {
        interactor.playHaptic(option: .selection)
        typing = typing == nil ? KeypadEntry(weight, fractionDigits: 2, wholeDigits: 3) : nil
    }

    func onTyped(_ entry: KeypadEntry) {
        typing = entry
        weight = entry.value
    }

    func onSlipPressed() {
        guard let slip else { return }
        interactor.playHaptic(option: .selection)
        typing = nil
        weight = slip
    }

    // MARK: - A whole rack

    /// The dumbbells a rack usually has.
    var rackWeights: [Double] {
        unit == .kilograms ? (1...20).map { Double($0) * 2.5 } : (1...20).map { Double($0) * 5 }
    }

    func isOnRack(_ weight: Double) -> Bool {
        host.gymProfile.rackItem(like: RackDraft(kind: .dumbbell, weight: weight, unit: unit)) != nil
    }

    func onManyPicked(_ isMany: Bool) {
        typing = nil
        picked = isMany ? [] : nil
    }

    func onRackWeightPressed(_ weight: Double) {
        guard !isOnRack(weight), var picked else { return }
        if picked.remove(weight) == nil { picked.insert(weight) }
        self.picked = picked
    }

    /// Slid over.
    func onRackWeightTouched(_ weight: Double) {
        guard !isOnRack(weight), picked?.contains(weight) == false else { return }
        interactor.playHaptic(option: .selection)
        picked?.insert(weight)
    }

    // MARK: - Done

    func onAddPressed() {
        guard canAdd else { return }
        var gym = host.gymProfile
        if let picked {
            for weight in picked.sorted() { gym.putOnRack(RackDraft(kind: .dumbbell, weight: weight, unit: unit)) }
        } else {
            gym.putOnRack(draft)
        }
        host.gymProfile = gym
        interactor.trackEvent(event: Event.added(kind: kind, count: picked?.count ?? 1))
        interactor.playHaptic(option: .success)
        router.dismissScreen()
    }

    func onMachinePressed() {
        let opener = RackMachineOpener(host: host, router: router, unit: interactor.rackUnit)
        router.showRackMachinesView(delegate: RackMachinesDelegate(host: host) { opener.open($0, id: $1) })
    }

    private static func start(_ kind: RackKind, _ unit: ExerciseWeightUnit) -> Double {
        switch kind {
        case .plate: unit == .kilograms ? 0.5 : 1.25
        case .bar: unit == .kilograms ? 10 : 35
        case .dumbbell: unit == .kilograms ? 12 : 25
        case .band: unit == .kilograms ? 20 : 45
        }
    }
}

extension RackAddPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case added(kind: RackKind, count: Int)

        var eventName: String {
            switch self {
            case .onAppear: "RackAddView_Appear"
            case .added: "RackAddView_Added"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear: nil
            case let .added(kind, count): ["kind": String(describing: kind), "count": count]
            }
        }

        var type: LogType { .analytic }
    }
}
