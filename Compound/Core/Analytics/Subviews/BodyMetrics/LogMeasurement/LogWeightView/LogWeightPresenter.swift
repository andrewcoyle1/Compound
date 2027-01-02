//
//  LogWeightPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 21/10/2025.
//

import SwiftUI

/// A body fat as it is logged, in percent. The range is Compound's own choice: wide enough for anybody, and too
/// narrow for a weight typed in its place.
enum BodyFat {
    static let range = 2.0...75.0

    static func words(_ percent: Double) -> String {
        (percent / 100).formatted(.percent.precision(.fractionLength(0...1)))
    }
}

@Observable
@MainActor
class LogWeightPresenter {
    private let interactor: LogWeightInteractor
    private let router: LogWeightRouter

    var selectedDate: Date
    var selectedKilograms: Int = 70
    var selectedKilogramsTenths: Int = 0
    var selectedPounds: Int = 154
    var selectedPoundsTenths: Int = 0
    var notes: String = ""
    /// In percent. Empty at first, never the last one: that was another reading.
    var bodyFat: Double?
    var unit: UnitOfWeight = .kilograms
    var isLoading: Bool = false
    /// Whether the value on show is somebody's: an earlier weight, or one set here. With neither, the ruler starts
    /// on a made-up weight, and that must not be saved by a tap.
    private(set) var isSet = false

    private var weightKg: Double {
        switch unit {
        case .kilograms:
            return DecimalWheelValue.combine(whole: selectedKilograms, tenths: selectedKilogramsTenths)
        case .pounds:
            let pounds = DecimalWheelValue.combine(whole: selectedPounds, tenths: selectedPoundsTenths)
            return UnitConversion.lbsToKg(pounds)
        }
    }

    // MARK: - The ruler

    /// What the ruler says, in the unit on show. The other unit follows, so that switching keeps the weight.
    var value: Double {
        get {
            unit == .kilograms
                ? DecimalWheelValue.combine(whole: selectedKilograms, tenths: selectedKilogramsTenths)
                : DecimalWheelValue.combine(whole: selectedPounds, tenths: selectedPoundsTenths)
        }
        set {
            let kilograms = unit == .kilograms ? newValue : UnitConversion.lbsToKg(newValue)
            (selectedKilograms, selectedKilogramsTenths) = DecimalWheelValue.split(kilograms)
            let pounds = unit == .pounds ? newValue : UnitConversion.kgToLbs(newValue)
            (selectedPounds, selectedPoundsTenths) = DecimalWheelValue.split(pounds)
            isSet = true
        }
    }

    var scale: RulerScale { unit == .kilograms ? .bodyWeight : .bodyWeightPounds }

    /// The latest weigh-in, in the unit on show.
    var lastTime: Double? {
        latestWeighIn.map { unit == .kilograms ? $0 : UnitConversion.kgToLbs($0) }
    }

    var isBodyFatRight: Bool { bodyFat.map(BodyFat.range.contains) ?? true }

    var lastBodyFat: String? {
        weightHistory
            .filter { $0.deletedAt == nil && $0.bodyFatPercentage != nil }
            .max { $0.date < $1.date }?
            .bodyFatPercentage.map(BodyFat.words)
    }

    func name(of unit: UnitOfWeight) -> String {
        (unit == .kilograms ? WeightUnitPreference.kilograms : .pounds).abbreviation
    }

    private var latestWeighIn: Double? {
        weightHistory
            .filter { $0.deletedAt == nil && $0.weightKg != nil }
            .max { $0.date < $1.date }?
            .weightKg
    }

    var weightHistory: [BodyMeasurementEntry] {
        interactor.bodyMeasurements
    }

    init(
        interactor: LogWeightInteractor,
        router: LogWeightRouter,
        date: Date = Date()
    ) {
        selectedDate = date
        self.interactor = interactor
        self.router = router
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    func loadInitialData() async {
        guard let user = interactor.currentUser else { return }

        // Set initial unit based on user preference
        if let preference = user.submittedWeightUnitPreference {
            unit = preference == .kilograms ? .kilograms : .pounds
        }

        // Start from the latest weigh-in, which is what Today and the charts show, and fall back to
        // the weight given at onboarding. That profile weight alone used to open the ruler on a
        // number days or weeks old. A whole-number entry saved before the tenths wheel existed
        // splits to a tenths digit of 0.
        if let currentWeight = latestWeighIn ?? user.submittedWeightKilograms {
            (selectedKilograms, selectedKilogramsTenths) = DecimalWheelValue.split(currentWeight)
            (selectedPounds, selectedPoundsTenths) = DecimalWheelValue.split(UnitConversion.kgToLbs(currentWeight))
            isSet = true
        }

    }

    func saveWeight() async {
        guard let user = interactor.currentUser, isBodyFatRight else { return }

        isLoading = true
        interactor.trackEvent(event: Event.saveStart)

        do {
            // Save weight entry
            let entry = BodyMeasurementEntry(authorId: user.userId, weightKg: weightKg, bodyFatPercentage: bodyFat, date: selectedDate)
            try await interactor.saveBodyMeasurement(bodyMeasurement: entry)

            // The profile keeps the latest weigh-in: one logged for an earlier day is history, not
            // what the user weighs now.
            let later = weightHistory
                .filter { $0.id != entry.id && $0.deletedAt == nil && $0.weightKg != nil && $0.date > entry.date }
                .max { $0.date < $1.date }
            try await interactor.updateWeight(userId: user.userId, weight: later?.weightKg ?? weightKg, weightUnitPreference: unit == .kilograms ? .kilograms : .pounds)
            interactor.trackEvent(event: Event.saveSuccess)

            interactor.playHaptic(option: .success)
            router.dismissScreen()
        } catch {
            interactor.trackEvent(event: Event.saveFail(error: error))
            interactor.playHaptic(option: .error)
            router.showAlert(title: String(localized: "Unable to Save Weight"), error: error)
        }

        isLoading = false
    }

    func onDismissPressed() {
        router.dismissScreen()
    }
}

extension LogWeightPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case saveStart
        case saveSuccess
        case saveFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear:    return "LogWeightView_Appear"
            case .onDisappear: return "LogWeightView_Disappear"
            case .saveStart:   return "LogWeightView_Save_Start"
            case .saveSuccess: return "LogWeightView_Save_Success"
            case .saveFail:    return "LogWeightView_Save_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .saveFail(let error): return error.eventParameters
            default:                   return nil
            }
        }

        var type: LogType {
            switch self {
            case .saveFail: return .severe
            default:        return .analytic
            }
        }
    }
}
