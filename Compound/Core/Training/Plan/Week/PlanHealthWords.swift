//
//  PlanHealthWords.swift
//  Compound
//
//  Why a week isn't what the plan first said. It is no diagnosis: where someone should be seen, it says so and nothing more.
//

import Foundation

struct PlanHealthWords: Equatable, Identifiable {
    let id: String
    let symbol: String
    let title: String
    let detail: String
    var isWarning = false

    /// The most urgent first.
    static func all(for content: RacePlanWeek) -> [PlanHealthWords] {
        let health = content.record?.state.health ?? PlanHealth()
        let notes = content.notes
        var words = looked(at: health, notes)
        words += stopped(health, notes)
        words += notes.compactMap(plain)
        return words
    }

    /// The sore spot that needs someone to look at it. A sore shin or foot says so even when it hurts little.
    private static func looked(at health: PlanHealth, _ notes: [HealthNote]) -> [PlanHealthWords] {
        let counted = (health.sore ?? []).filter { $0.pain > PlanHealthRules.finePain }
        let isBone = notes.contains(.boneCheck)
        guard isBone || notes.contains(.getItChecked),
              let spot = counted.first(where: { isBone ? PlanHealthRules.bone.contains($0.area) : true }) else { return [] }
        let detail = if isBone {
            String(localized: "It can be the bone. Don’t run until a physio or a doctor has seen it.")
        } else if spot.pain > PlanHealthRules.mostPain {
            String(localized: "Pain above \(PlanHealthRules.mostPain) of 10 needs a physio or a doctor.")
        } else {
            String(localized: "Pain that is worse the next morning needs a physio or a doctor.")
        }
        return [PlanHealthWords(id: "looked", symbol: Symbol.getChecked, title: spot.area.getItChecked, detail: detail, isWarning: true)]
    }

    /// What a stopped sport became.
    private static func stopped(_ health: PlanHealth, _ notes: [HealthNote]) -> [PlanHealthWords] {
        guard notes.contains(.stopped) else { return [] }
        let stopped = health.stoppedSports
        return stopped.map { sport in
            let instead = PlanHealthRules.instead[sport].first { !stopped.contains($0) }
            return PlanHealthWords(
                id: "stopped-\(sport.rawValue)", symbol: (instead ?? sport).symbol,
                title: title(stopped: sport, instead: instead), detail: detail(instead: instead)
            )
        }
    }

    private static func title(stopped sport: PlanSport, instead: PlanSport?) -> String {
        switch (sport, instead) {
        case (.run, .ride?): String(localized: "Your runs are easy rides this week")
        case (.run, _?): String(localized: "Your runs are easy swims this week")
        case (.ride, _?): String(localized: "Your rides are easy swims this week")
        case (.run, nil): String(localized: "No running this week")
        case (.ride, nil): String(localized: "No riding this week")
        case (.swim, _): String(localized: "No swimming this week")
        }
    }

    private static func detail(instead: PlanSport?) -> String {
        switch instead {
        case .ride?: String(localized: "An hour and a half at most. Nothing is made up later.")
        case .swim?: String(localized: "An hour at most. Nothing is made up later.")
        default: String(localized: "Nothing is made up later.")
        }
    }

    private static func plain(_ note: HealthNote) -> PlanHealthWords? {
        switch note {
        case .getItChecked, .boneCheck, .stopped, .swapped: nil
        case .eased:
            PlanHealthWords(
                id: note.rawValue, symbol: Symbol.goLower, title: String(localized: "An easier week for that"),
                detail: String(localized: "The hard sessions are easy, and the long one is shorter.")
            )
        case .headCold:
            PlanHealthWords(
                id: note.rawValue, symbol: Symbol.goLower, title: String(localized: "Short and easy with a cold"),
                detail: String(localized: "\(PlanHealthRules.headColdMost) minutes at most. Stop if it goes to your chest or you get a fever.")
            )
        case .noTraining:
            PlanHealthWords(
                id: note.rawValue, symbol: Symbol.restDay, title: String(localized: "No training this week"),
                detail: String(localized: "Rest until it is gone. See a doctor if it gets worse or doesn’t clear."), isWarning: true
            )
        case .comingBack:
            PlanHealthWords(
                id: note.rawValue, symbol: Symbol.undo, title: String(localized: "Back in gently"),
                detail: String(localized: "Shorter and easy this week. Then your plan goes on.")
            )
        case .planAgain:
            PlanHealthWords(
                id: note.rawValue, symbol: Symbol.racePlan, title: String(localized: "That was a long break"),
                detail: String(localized: "After four weeks off, a new plan fits better than this one.")
            )
        case .raceInDoubt:
            PlanHealthWords(
                id: note.rawValue, symbol: Symbol.race, title: String(localized: "You race this week"),
                detail: String(localized: "Ask a physio or a doctor before you start."), isWarning: true
            )
        }
    }
}
