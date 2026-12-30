import SwiftUI

/// Every weigh-in, to read, change or delete. The line over them is Progress's.
@Observable
@MainActor
class ScaleWeightPresenter {

    private let interactor: ScaleWeightInteractor
    private let router: ScaleWeightRouter

    private(set) var pickedId: String?
    /// The weight on the ruler while one is being changed, in the person's unit.
    var changing: Double?
    /// The last one deleted, which can be put back until something else is picked.
    private(set) var deleted: BodyMeasurementEntry?
    private(set) var isSaving = false

    init(interactor: ScaleWeightInteractor, router: ScaleWeightRouter) {
        self.interactor = interactor
        self.router = router
    }

    // MARK: - What it shows

    /// Weight is stored in kilograms and shown in the person's own unit.
    var weightUnit: WeightUnitPreference {
        interactor.currentUser?.submittedWeightUnitPreference ?? .kilograms
    }

    /// Read live, so that weigh-ins imported from Apple Health appear while the screen is open.
    var weighIns: WeighIns { WeighIns(interactor.bodyMeasurements) }

    var scale: RulerScale {
        weightUnit == .kilograms ? .bodyWeight : RulerScale(range: 44...880, step: 0.1, marksPerNumber: 10)
    }

    /// "82.4"
    func figure(_ kilograms: Double) -> String {
        shown(kilograms).formatted(.number.precision(.fractionLength(1)))
    }

    private func shown(_ kilograms: Double) -> Double {
        UnitConversion.convertWeight(kilograms, to: weightUnit)
    }

    /// What a weigh-in far off the others was probably meant to be, in the person's unit.
    func likelyMeant(_ item: WeighIns.Item, in weighIns: WeighIns) -> Double? {
        guard item.isFarOff else { return nil }
        let others = weighIns.items.filter { !$0.isFarOff }
        let nearest = others.min { abs($0.entry.date.timeIntervalSince(item.entry.date)) < abs($1.entry.date.timeIntervalSince(item.entry.date)) }
        return nearest.flatMap { WeighIns.likelyMeant(shown(item.kilograms), usual: shown($0.kilograms)) }
    }

    // MARK: - Actions

    func onAppear() async {
        await interactor.syncWeightFromHealthKit()
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    func onAddPressed() {
        router.showLogWeightView()
    }

    /// A second tap lets go of it.
    func onPicked(_ item: WeighIns.Item) {
        pickedId = pickedId == item.id ? nil : item.id
        changing = nil
        deleted = nil
    }

    func onChangePressed(_ item: WeighIns.Item) {
        changing = shown(item.kilograms)
    }

    func onCancelChangePressed() {
        changing = nil
    }

    /// Saves a weight given in the person's unit.
    func onSavePressed(_ weight: Double, for item: WeighIns.Item) async {
        let kilograms = UnitConversion.convertWeightToKg(weight, from: weightUnit)
        let isLatest = weighIns.items.first?.id == item.id
        interactor.trackEvent(event: Event.changeEntryStart)
        guard await save(item.entry.withWeight(kilograms), failure: Event.changeEntryFail) else { return }
        interactor.trackEvent(event: Event.changeEntrySuccess)
        changing = nil
        pickedId = nil
        // The profile keeps the latest weigh-in's weight.
        if isLatest, let userId = interactor.currentUser?.userId {
            try? await interactor.updateWeight(userId: userId, weight: kilograms, weightUnitPreference: weightUnit)
        }
    }

    /// Clears the weight and leaves what else was measured that day.
    func onDeletePressed(_ item: WeighIns.Item) async {
        interactor.trackEvent(event: Event.deleteEntryStart)
        guard await save(item.entry.withCleared(.weightKg), failure: Event.deleteEntryFail) else { return }
        interactor.trackEvent(event: Event.deleteEntrySuccess)
        deleted = item.entry
        pickedId = nil
        changing = nil
    }

    func onPutBackPressed() async {
        guard let entry = deleted, await save(entry, failure: Event.changeEntryFail) else { return }
        interactor.trackEvent(event: Event.entryPutBack)
        deleted = nil
    }

    private func save(_ entry: BodyMeasurementEntry, failure: (Error) -> Event) async -> Bool {
        guard !isSaving else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            try await interactor.saveBodyMeasurement(bodyMeasurement: entry)
            interactor.playHaptic(option: .success)
            return true
        } catch {
            interactor.trackEvent(event: failure(error))
            interactor.playHaptic(option: .error)
            router.showSimpleAlert(title: String(localized: "Unable to Save Weight"), subtitle: String(localized: "Please try again."))
            return false
        }
    }
}

extension ScaleWeightPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case deleteEntryStart
        case deleteEntrySuccess
        case deleteEntryFail(error: Error)
        case changeEntryStart
        case changeEntrySuccess
        case changeEntryFail(error: Error)
        case entryPutBack

        var eventName: String {
            switch self {
            case .onAppear:           return "ScaleWeightView_Appear"
            case .onDisappear:        return "ScaleWeightView_Disappear"
            case .deleteEntryStart:   return "ScaleWeightView_DeleteEntry_Start"
            case .deleteEntrySuccess: return "ScaleWeightView_DeleteEntry_Success"
            case .deleteEntryFail:    return "ScaleWeightView_DeleteEntry_Fail"
            case .changeEntryStart:   return "ScaleWeightView_ChangeEntry_Start"
            case .changeEntrySuccess: return "ScaleWeightView_ChangeEntry_Success"
            case .changeEntryFail:    return "ScaleWeightView_ChangeEntry_Fail"
            case .entryPutBack:       return "ScaleWeightView_Entry_PutBack"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .deleteEntryFail(error: let error), .changeEntryFail(error: let error): return error.eventParameters
            default: return nil
            }
        }

        var type: LogType {
            switch self {
            case .deleteEntryFail, .changeEntryFail: return .severe
            default: return .analytic
            }
        }
    }
}
