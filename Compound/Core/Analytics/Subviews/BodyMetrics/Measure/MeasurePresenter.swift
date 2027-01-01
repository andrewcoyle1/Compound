//
//  MeasurePresenter.swift
//  Compound
//

import SwiftUI

struct MeasureDelegate {
    /// Where to begin, or nil for the first of last time's places.
    var kind: BodyMeasurementKind?
}

@MainActor
protocol MeasureInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    var bodyMeasurements: [BodyMeasurementEntry] { get }
    func saveBodyMeasurement(bodyMeasurement: BodyMeasurementEntry) async throws
}

extension CoreInteractor: MeasureInteractor { }

@MainActor
protocol MeasureRouter: GlobalRouter {
    /// One place on another day.
    func showLogMeasurementView(kind: BodyMeasurementKind, onGone: @escaping () -> Void)
}

extension CoreRouter: MeasureRouter { }

/// Several places one after another, starting with the ones measured last time. Each is saved as it is
/// done, so stopping halfway loses nothing.
@Observable
@MainActor
final class MeasurePresenter {
    private let interactor: MeasureInteractor
    private let router: MeasureRouter
    private let now: Date
    private let calendar: Calendar

    private(set) var places: [BodyMeasurementKind]
    private(set) var current: BodyMeasurementKind
    /// What was saved in this round, in centimeters.
    private(set) var done: [BodyMeasurementKind: Double] = [:]
    /// What the ruler says, in the person's unit.
    var value: Double = 0 { didSet { isSet = true } }
    /// Whether that is somebody's figure: from before, or set here. With neither, the ruler starts on a made-up
    /// one, and that must not be saved by a tap.
    private(set) var isSet = false
    private(set) var isSaving = false

    /// Today's entry as this round has left it. One entry holds the whole day.
    private var entry: BodyMeasurementEntry?

    /// For somebody who has never measured: the places that say most about a change in weight.
    static let firstPlaces: [BodyMeasurementKind] = [.waist, .hips, .chest]

    init(
        interactor: MeasureInteractor,
        router: MeasureRouter,
        delegate: MeasureDelegate,
        now: Date = Date(),
        calendar: Calendar = .current
    ) {
        self.interactor = interactor
        self.router = router
        self.now = now
        self.calendar = calendar
        var places = Self.lastPlaces(interactor.bodyMeasurements, calendar: calendar)
        if places.isEmpty { places = Self.firstPlaces }
        if let kind = delegate.kind, !places.contains(kind) { places.insert(kind, at: 0) }
        self.places = places
        current = delegate.kind ?? places[0]
        value = figureBefore(current) ?? Self.middle(current, in: lengthUnit)
        isSet = figureBefore(current) != nil
    }

    /// The places measured on the latest day that has any, from the neck down.
    private static func lastPlaces(_ entries: [BodyMeasurementEntry], calendar: Calendar) -> [BodyMeasurementKind] {
        let measured = entries.filter { entry in
            entry.deletedAt == nil && BodyMeasurementKind.allCases.contains { entry[keyPath: $0.entryValue] != nil }
        }
        guard let latest = measured.map(\.date).max() else { return [] }
        let thatDay = measured.filter { calendar.isDate($0.date, inSameDayAs: latest) }
        return BodyMeasurementKind.allCases.filter { kind in thatDay.contains { $0[keyPath: kind.entryValue] != nil } }
    }

    // MARK: - What it shows

    var lengthUnit: LengthUnitPreference {
        interactor.currentUser?.submittedLengthUnitPreference ?? .centimeters
    }

    var unit: String { lengthUnit.measurementAbbreviation }

    var scale: RulerScale { .tape(isMetric: lengthUnit == .centimeters) }

    /// The places not in this round.
    var others: [BodyMeasurementKind] { BodyMeasurementKind.allCases.filter { !places.contains($0) } }

    /// The one after this that isn't done yet, going round to the start.
    var next: BodyMeasurementKind? {
        guard let index = places.firstIndex(of: current) else { return nil }
        return (places[(index + 1)...] + places[..<index]).first { done[$0] == nil }
    }

    /// What this place was the last time, in the person's unit. Today's own figure is not "last time".
    func lastTime(_ kind: BodyMeasurementKind) -> Double? {
        interactor.bodyMeasurements
            .filter { $0.deletedAt == nil && $0[keyPath: kind.entryValue] != nil && !calendar.isDate($0.date, inSameDayAs: now) }
            .max { $0.date < $1.date }
            .flatMap { $0[keyPath: kind.entryValue] }
            .map(inUnit)
    }

    func figure(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)))
    }

    /// "39", under a place that is done.
    func doneFigure(_ kind: BodyMeasurementKind) -> String? {
        done[kind].map { inUnit($0).formatted(.number.precision(.fractionLength(0...1))) }
    }

    private func inUnit(_ centimeters: Double) -> Double {
        UnitConversion.convertLength(centimeters, to: lengthUnit)
    }

    /// Today's figure for this place, else last time's.
    private func figureBefore(_ kind: BodyMeasurementKind) -> Double? {
        if let saved = done[kind] ?? todays?[keyPath: kind.entryValue] { return rounded(inUnit(saved)) }
        return lastTime(kind).map(rounded)
    }

    /// Where the ruler starts for a place never measured.
    private static func middle(_ kind: BodyMeasurementKind, in unit: LengthUnitPreference) -> Double {
        Double(unit == .centimeters ? kind.defaultCentimetres : kind.defaultInches)
    }

    private func rounded(_ value: Double) -> Double { (value * 10).rounded() / 10 }

    private var todays: BodyMeasurementEntry? {
        entry ?? storedToday
    }

    private var storedToday: BodyMeasurementEntry? {
        interactor.bodyMeasurements.first { $0.deletedAt == nil && calendar.isDate($0.date, inSameDayAs: now) }
    }

    // MARK: - Actions

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear(saved: done.count))
    }

    func onPlacePicked(_ kind: BodyMeasurementKind) {
        current = kind
        let before = figureBefore(kind)
        value = before ?? Self.middle(kind, in: lengthUnit)
        isSet = before != nil
    }

    func onPlaceAdded(_ kind: BodyMeasurementKind) {
        guard !places.contains(kind) else { return }
        places.append(kind)
        onPlacePicked(kind)
    }

    func onAnotherDayPressed() {
        let kind = current
        let before = figureBefore(kind)
        router.showLogMeasurementView(kind: kind, onGone: { [weak self] in self?.onAnotherDayGone(kind, before: before) })
    }

    /// "Another day" can be today. What was saved there is the newest, so it is read again: with the older
    /// entry, the next save here put the old figure back.
    private func onAnotherDayGone(_ kind: BodyMeasurementKind, before: Double?) {
        if let stored = storedToday {
            entry = stored
            for place in done.keys { done[place] = stored[keyPath: place.entryValue] ?? done[place] }
        }
        // A figure being set when the sheet opened stays, unless the sheet changed what this place had.
        if current == kind, figureBefore(kind) != before { onPlacePicked(kind) }
    }

    func onSkipPressed() {
        if let next { onPlacePicked(next) }
    }

    /// Saves this place and goes to the next, or closes after the last.
    func onSavePressed() async {
        guard isSet, !isSaving, let userId = interactor.currentUser?.userId else { return }
        isSaving = true
        defer { isSaving = false }
        let kind = current
        let centimeters = UnitConversion.convertLengthToCm(value, from: lengthUnit)
        let updated = (todays ?? BodyMeasurementEntry(authorId: userId, date: now)).withUpdated(kind.update(to: centimeters))
        do {
            try await interactor.saveBodyMeasurement(bodyMeasurement: updated)
        } catch {
            interactor.trackEvent(event: Event.saveFail(kind: kind, error: error))
            interactor.playHaptic(option: .error)
            router.showAlert(title: String(localized: "Unable to Save Measurement"), error: error)
            return
        }
        entry = updated
        done[kind] = centimeters
        interactor.trackEvent(event: Event.saved(kind: kind))
        interactor.playHaptic(option: .success)
        if let next { onPlacePicked(next) } else { router.dismissScreen() }
    }

    func onClosePressed() {
        router.dismissScreen()
    }

    enum Event: LoggableEvent {
        case onAppear
        case onDisappear(saved: Int)
        case saved(kind: BodyMeasurementKind)
        case saveFail(kind: BodyMeasurementKind, error: Error)

        var eventName: String {
            switch self {
            case .onAppear: return "MeasureView_Appear"
            case .onDisappear: return "MeasureView_Disappear"
            case .saved: return "MeasureView_Save_Success"
            case .saveFail: return "MeasureView_Save_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear: return nil
            case .onDisappear(let saved): return ["saved": saved]
            case .saved(let kind): return ["measurement": kind.rawValue]
            case .saveFail(let kind, let error): return error.eventParameters.merging(["measurement": kind.rawValue]) { $1 }
            }
        }

        var type: LogType {
            if case .saveFail = self { return .severe }
            return .analytic
        }
    }
}
