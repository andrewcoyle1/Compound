//
//  SettingText.swift
//  Compound
//
//  A setting's value in words, and what can be picked instead.
//

import Foundation

struct SettingOption: Identifiable, Equatable {
    let id: String
    let title: String
}

extension SettingKey {

    /// What there is to pick from. Empty for a switch, a time or the rests.
    var options: [SettingOption] {
        switch self {
        case .weight:
            [WeightUnitPreference.kilograms, .pounds].map { SettingOption(id: $0.rawValue, title: $0.displayName) }
        case .height:
            [
                SettingOption(id: LengthUnitPreference.centimeters.rawValue, title: String(localized: "Centimeters")),
                SettingOption(id: LengthUnitPreference.inches.rawValue, title: String(localized: "Feet, inches"))
            ]
        case .distance:
            [
                SettingOption(id: DistanceUnitPreference.kilometers.rawValue, title: String(localized: "Kilometers")),
                SettingOption(id: DistanceUnitPreference.miles.rawValue, title: String(localized: "Miles"))
            ]
        case .goesUpFirst:
            [
                SettingOption(id: ProgressionAdjustmentMode.repsFirst.rawValue, title: String(localized: "Reps First")),
                SettingOption(id: ProgressionAdjustmentMode.weightFirst.rawValue, title: String(localized: "Weight First"))
            ]
        case .setStartsWith:
            [
                SettingOption(id: InitialLogFillOption.smartProgression.rawValue, title: String(localized: "My Aim")),
                SettingOption(id: InitialLogFillOption.previousValues.rawValue, title: String(localized: "Last Time")),
                SettingOption(id: InitialLogFillOption.empty.rawValue, title: String(localized: "Empty"))
            ]
        case .weekDay:
            Calendar.current.weekdaySymbols.enumerated().map { SettingOption(id: String($0.offset + 1), title: $0.element.capitalized) }
        default:
            []
        }
    }

    func text(_ value: SettingValue) -> String {
        switch value {
        case .flag(let isOn): Self.switchText(isOn)
        case .option(let id): options.first { $0.id == id }?.title ?? Format.placeholder
        case .hour(let hour): Self.hourText(hour)
        case .rest(let times): [times.heavy, times.big, times.small].map { Self.restText($0) }.joined(separator: ", ")
        }
    }

    static func switchText(_ isOn: Bool) -> String {
        if isOn { return String(localized: "On") }
        return String(localized: "Off")
    }

    static func restText(_ seconds: Int) -> String { Format.duration(TimeInterval(seconds)) }

    static func hourText(_ hour: Int) -> String {
        (Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now) ?? .now)
            .formatted(date: .omitted, time: .shortened)
    }

    /// "Rest between sets, 4:00, 2:00, 1:30, changed by you, we suggest 3:00, 2:00, 1:30".
    func spoken(_ value: SettingValue, ours: SettingValue) -> String {
        guard value != ours else { return "\(title), \(text(value))" }
        return String(localized: "\(title), \(text(value)), changed by you, we suggest \(text(ours))")
    }
}
