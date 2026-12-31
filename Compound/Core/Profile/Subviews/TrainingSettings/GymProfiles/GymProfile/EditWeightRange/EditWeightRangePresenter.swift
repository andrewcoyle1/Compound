import SwiftUI

@Observable
@MainActor
class EditWeightRangePresenter {

    private let interactor: EditWeightRangeInteractor
    private let router: EditWeightRangeRouter

    private let rangeBinding: Binding<WeightStack>
    let equipmentName: String
    let imageName: String?
    private let onOnlyNumbers: (() -> Void)?

    /// Edited here and written through to the machine. The sheet reads this copy rather than the
    /// binding, because a binding handed to a routed sheet keeps answering with its opening value,
    /// and a list of add-ons would never show the one just added.
    var stack: WeightStack {
        didSet {
            rangeBinding.wrappedValue = stack
        }
    }

    /// The increment the screen opened on, so an unusable one can be put back rather than replaced
    /// with a guess.
    private let openingIncrement: Double

    /// The add-on and pin weight being typed, before Add puts them on the stack.
    var newAddOn: Double?
    var newPinWeight: Double?

    init(interactor: EditWeightRangeInteractor, router: EditWeightRangeRouter, delegate: EditWeightRangeDelegate) {
        self.interactor = interactor
        self.router = router
        self.rangeBinding = delegate.range
        self.equipmentName = delegate.equipmentName
        self.stack = delegate.range.wrappedValue
        self.onOnlyNumbers = delegate.onOnlyNumbers
        self.openingIncrement = delegate.range.wrappedValue.increment
        self.imageName = delegate.machine.flatMap { MachineArt(exercises: interactor.allExercises).image(for: $0) }
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        repairRange()
        interactor.trackEvent(event: Event.onDisappear)
    }

    func onDismissPressed() {
        repairRange()
        router.dismissScreen()
    }

    var canBeOnlyNumbers: Bool { onOnlyNumbers != nil }

    /// It has levels and no weights: its own page takes this one's place.
    func onOnlyNumbersPressed() {
        interactor.playHaptic(option: .selection)
        onOnlyNumbers?()
        router.dismissScreen()
    }

    // MARK: - The stack as it looks

    /// The plate being changed, for a stack whose steps change part of the way down.
    private(set) var pickedSlab: Int?

    var slabs: [Double] { stack.pinPositions }

    func onSlabPressed(_ index: Int) {
        interactor.playHaptic(option: .selection)
        typing = nil
        pickedSlab = pickedSlab == index ? nil : index
    }

    func onTopPlateStepped(up isUp: Bool) {
        typing = nil
        guard let top = slabs.first else { return }
        change { $0.setTopPlate(WeightStack.usualStep(from: top, up: isUp)) }
    }

    func onStepStepped(up isUp: Bool) {
        typing = nil
        change { $0.setStep(WeightStack.usualStep(from: $0.increment, up: isUp)) }
    }

    func onCountStepped(up isUp: Bool) {
        typing = nil
        change { $0.setSlabCount(slabs.count + (isUp ? 1 : -1)) }
        if let pickedSlab, pickedSlab >= slabs.count { self.pickedSlab = nil }
    }

    /// The picked plate's step, and that of those under it.
    func onSlabStepped(up isUp: Bool) {
        typing = nil
        guard let pickedSlab, let step = stack.step(at: pickedSlab) else { return }
        change { $0.setStep(WeightStack.usualStep(from: step, up: isUp), from: pickedSlab) }
    }

    /// Back to one step all the way down.
    func onEvenPressed() {
        typing = nil
        pickedSlab = nil
        change { $0.setStep(openingIncrement > 0 ? openingIncrement : Self.fallbackIncrement(for: $0.unit)) }
    }

    // MARK: - Typing a weight

    /// A weight on this page that can be typed, for one the minus and plus don't stop at.
    enum TypedWeight: Equatable {
        case topPlate, step
        /// The picked plate's step.
        case slab(Int)
    }

    struct Typing: Equatable {
        let weight: TypedWeight
        var entry: KeypadEntry
    }

    private(set) var typing: Typing?

    /// Opens the keypad on this weight, or closes it when it is the one being typed.
    func onFigurePressed(_ weight: TypedWeight) {
        interactor.playHaptic(option: .selection)
        guard typing?.weight != weight, let value = value(of: weight) else {
            typing = nil
            return
        }
        typing = Typing(weight: weight, entry: KeypadEntry(value, fractionDigits: 2, wholeDigits: 3))
    }

    /// The stack follows each key. Nothing, or a zero on the way to 0.5, leaves it as it was.
    func onTyped(_ entry: KeypadEntry) {
        guard let weight = typing?.weight else { return }
        typing?.entry = entry
        switch weight {
        case .topPlate: stack.setTopPlate(entry.value)
        case .step: stack.setStep(entry.value)
        case .slab(let index): stack.setStep(entry.value, from: index)
        }
    }

    /// What the page shows for this weight: the keys pressed so far, or what it is.
    func figure(of weight: TypedWeight) -> String {
        if let typing, typing.weight == weight { return typing.entry.display() }
        return WeightStepper.format(value(of: weight) ?? 0)
    }

    private func value(of weight: TypedWeight) -> Double? {
        switch weight {
        case .topPlate: slabs.first
        case .step: stack.increment
        case .slab(let index): stack.step(at: index)
        }
    }

    private func change(_ edit: (inout WeightStack) -> Void) {
        var changed = stack
        edit(&changed)
        guard changed != stack else { return }
        interactor.playHaptic(option: .selection)
        stack = changed
    }

    // MARK: - Add-ons

    /// Why the add-on being typed cannot be added; nil when it can, or when nothing is typed.
    var addOnMessage: String? {
        guard let value = newAddOn else { return nil }
        guard value > 0 else { return String(localized: "An add-on must weigh more than zero.") }
        guard stack.addOns.count < WeightStack.maxAddOns else {
            return String(localized: "A stack can have up to \(WeightStack.maxAddOns) add-ons.")
        }
        return nil
    }

    var canAddAddOn: Bool { newAddOn != nil && addOnMessage == nil }

    /// Two equal add-ons are allowed: a pair of 2 kg toggles, or a lever with three positions.
    func onAddAddOnPressed() {
        guard canAddAddOn, let value = newAddOn else { return }
        stack.addOns.append(value)
        newAddOn = nil
        interactor.playHaptic(option: .success)
    }

    func onDeleteAddOns(at offsets: IndexSet) {
        stack.addOns.remove(atOffsets: offsets)
    }

    // MARK: - Uneven stack

    /// An uneven stack lists its pin weights instead of the lightest, heaviest and step.
    var isUneven: Bool {
        get { stack.weights != nil }
        set { stack.weights = newValue ? (stack.weights ?? []) : nil }
    }

    /// Why the pin weight being typed cannot be added; nil when it can, or when nothing is typed.
    var pinWeightMessage: String? {
        guard let value = newPinWeight else { return nil }
        guard value > 0 else { return String(localized: "A pin weight must be more than zero.") }
        guard !(stack.weights ?? []).contains(where: { abs($0 - value) < WeightStep.epsilon }) else {
            return String(localized: "This weight is already on the stack.")
        }
        return nil
    }

    var canAddPinWeight: Bool { newPinWeight != nil && pinWeightMessage == nil }

    func onAddPinWeightPressed() {
        guard canAddPinWeight, let value = newPinWeight else { return }
        stack.weights = ((stack.weights ?? []) + [value]).sorted()
        newPinWeight = nil
        interactor.playHaptic(option: .success)
    }

    func onDeletePinWeights(at offsets: IndexSet) {
        stack.weights?.remove(atOffsets: offsets)
    }

    // MARK: - Repair

    /// Puts a stack back into a state weights can actually be picked from.
    ///
    /// Every field here is free text, so a stack can be left with its heaviest pin below its
    /// lightest, or with no increment at all — most easily by clearing the field, which reads as
    /// zero. Both break the rounding that decides what load a machine can be set to: a zero
    /// increment divides by zero and every suggested weight comes back as not-a-number, and an end
    /// below the start clamps every weight to the start, so a whole gym's cable stack reads as its
    /// lightest plate. An uneven stack left with no weights goes back to its grid.
    ///
    /// The add-a-stack screen refuses these outright, but editing one has no such guard, so the
    /// repair happens as the screen is left rather than while the user is still typing.
    private func repairRange() {
        var value = stack

        if value.maxWeight < value.minWeight {
            (value.minWeight, value.maxWeight) = (value.maxWeight, value.minWeight)
        }
        if value.increment <= 0 {
            value.increment = openingIncrement > 0 ? openingIncrement : Self.fallbackIncrement(for: value.unit)
        }
        if value.weights?.isEmpty == true {
            value.weights = nil
        }

        if value != stack {
            stack = value
        }
    }

    /// Used only when the range arrived with an unusable increment too, so there is nothing to
    /// restore: the smallest step the equipment lists are usually built in.
    private static func fallbackIncrement(for unit: ExerciseWeightUnit) -> Double {
        switch unit {
        case .kilograms:    return 2.5
        case .pounds:       return 5
        }
    }
}

extension EditWeightRangePresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear

        var eventName: String {
            switch self {
            case .onAppear: return "EditWeightRangeView_Appear"
            case .onDisappear: return "EditWeightRangeView_Disappear"
            }
        }

        var parameters: [String: Any]? {
            nil
        }

        var type: LogType {
            .analytic
        }
    }
}
