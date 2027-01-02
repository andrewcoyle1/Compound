//
//  TodayCardio.swift
//  Compound
//
//  What the training plan has for today: its swims, rides and runs, its week, and when to lift.
//

import Foundation

/// One swim, ride or run planned for today.
struct TodayCardio: Equatable, Identifiable {
    let delegate: RacePlanSessionDelegate
    let sport: PlanSport
    /// "Ride for an hour", then "You rode for an hour".
    let title: String
    /// "Threshold repeats", then "3 × 8 min at 182 to 210 W".
    let lines: [String]
    let isDone: Bool

    var id: String { "cardio-\(delegate.index)" }
}

/// The training plan as Today shows it.
struct TodayRacePlan: Equatable {

    /// One session of the week, as wide as it is long.
    struct Bar: Equatable, Identifiable {
        let id: Int
        let minutes: Int
        let state: BarState
    }

    enum BarState: Equatable { case done, today, toCome }

    struct Note: Equatable {
        let title: String
        let detail: String
        /// It is about the lighter workout, which has its own method note.
        var isLight = false
    }

    let weekId: String
    /// "1:00", and "8:05".
    let done: String
    let planned: String
    let bars: [Bar]
    let cardio: [TodayCardio]
    /// The plan has no lift today, so the program's next workout is not what the day opens on.
    let liftWaits: Bool
    let liftNote: Note?
    let hasProposal: Bool

    init(_ week: RacePlanWeek, tomorrow: RacePlanWeek?, today: String, thresholds: PlanThresholds, wording: PlanWording, hasProposal: Bool) {
        let sessions = week.matches.planned
        let onToday = sessions.filter { $0.session.day == today && !$0.isSkipped }
        weekId = week.week.id
        done = wording.hours(week.matches.doneMinutes)
        planned = wording.hours(week.plannedMinutes)
        bars = sessions.filter { $0.session.kind.sport != nil && (!$0.isSkipped || $0.done != nil) }.map { planned in
            Bar(
                id: planned.index, minutes: planned.session.minutes,
                state: planned.done != nil ? .done : planned.session.day == today ? .today : .toCome
            )
        }
        cardio = onToday.compactMap { planned in
            planned.session.kind.sport.map { sport in
                let workout = week.workouts[planned.index]
                return TodayCardio(
                    delegate: RacePlanSessionDelegate(weekId: week.week.id, index: planned.index), sport: sport,
                    title: planned.done.map { wording.done(sport, $0.minutes) } ?? wording.invitation(sport, planned.session.minutes),
                    lines: [workout?.name.title, wording.line(planned.session, workout, thresholds)].compactMap { $0 },
                    isDone: planned.done != nil
                )
            }
        }
        let lift = onToday.first { $0.session.kind == .lift }
        liftWaits = lift == nil
        let next = PlanDay.adding(1, to: today)
        if let lift, lift.session.effort == .light {
            // A sore spot or an illness makes a lift light as well, and then it isn't the week's work.
            let isPlannedLight = week.week.week.sessions[lift.index].effort == .light
            liftNote = Note(
                title: String(localized: "A light lift in your plan today"),
                detail: isPlannedLight
                    ? String(localized: "Your legs have other work this week.") : String(localized: "Because of how you are this week."),
                isLight: true
            )
        } else if lift == nil, tomorrow?.matches.planned.contains(where: { $0.session.day == next && $0.session.kind == .lift }) == true {
            liftNote = Note(title: String(localized: "Lift tomorrow"), detail: String(localized: "The next workout in your program, as always."))
        } else {
            liftNote = nil
        }
        self.hasProposal = hasProposal
    }
}

extension PlanWording {
    /// "Ride for an hour", "Run for 45 minutes", "Ride for 2:15 hours".
    func invitation(_ sport: PlanSport, _ minutes: Int) -> String {
        let length = stretch(minutes)
        return switch sport {
        case .swim: String(localized: "Swim for \(length)")
        case .ride: String(localized: "Ride for \(length)")
        case .run: String(localized: "Run for \(length)")
        }
    }

    /// "You rode for an hour", once it is done.
    func done(_ sport: PlanSport, _ minutes: Int) -> String {
        let length = stretch(minutes)
        return switch sport {
        case .swim: String(localized: "You swam for \(length)")
        case .ride: String(localized: "You rode for \(length)")
        case .run: String(localized: "You ran for \(length)")
        }
    }

    private func stretch(_ minutes: Int) -> String {
        switch minutes {
        case 60: String(localized: "an hour")
        case ..<60: spoken(minutes)
        default: String(localized: "\(hours(minutes)) hours")
        }
    }
}
