//
//  LightDay.swift
//  Compound
//
//  Whether a workout is lighter than planned, and why. Today, every Start button, the widgets and the reminders
//  ask here, so a workout is cut by `WorkoutSessionModel.applyDeload` once, however many reasons there are.
//

import Foundation

/// Why a workout is lighter. Kept on this phone: the workout itself only says that it was (`is_deload`).
enum LightDay: Hashable, Sendable {
    /// The round is the block's easy one.
    case easyRound
    /// Somebody picked "Make it lighter", for that workout on that day.
    case asked

    var method: MethodInfo {
        switch self {
        case .easyRound: .mesocycleDeload
        case .asked: .lighterDay
        }
    }
}

/// "Make it lighter", for one workout on the day it was asked.
struct LighterAsk: Codable, Equatable, Sendable {
    let day: Date
    let mesocycleId: String
    /// From 1.
    let round: Int
    let templateId: String

    func covers(templateId: String, round: Int?, mesocycleId: String?, now: Date, calendar: Calendar = .current) -> Bool {
        self.templateId == templateId && self.round == round && self.mesocycleId == mesocycleId && calendar.isDate(day, inSameDayAs: now)
    }
}

@MainActor
protocol LightDayReading {
    /// What was asked for last, whichever day that was.
    var lighterAsk: LighterAsk? { get }
}

extension LightDayReading {
    /// For a conformer where nobody asks.
    var lighterAsk: LighterAsk? { nil }

    /// Nil for a workout as planned. `round` is from 1, and nil for a workout started on its own.
    func lightDay(for templateId: String, round: Int?, of mesocycle: Mesocycle?, now: Date = Date(), calendar: Calendar = .current) -> LightDay? {
        LightDay(templateId: templateId, round: round, mesocycle: mesocycle, ask: lighterAsk, now: now, calendar: calendar)
    }
}

extension LightDay {
    /// An easy round comes first: it is light already, and asking changes nothing.
    init?(templateId: String, round: Int?, mesocycle: Mesocycle?, ask: LighterAsk?, now: Date, calendar: Calendar = .current) {
        if let round, let mesocycle, MesocycleSchedule.isDeload(cycleIndex: round, of: mesocycle) {
            self = .easyRound
        } else if ask?.covers(templateId: templateId, round: round, mesocycleId: mesocycle?.id, now: now, calendar: calendar) == true {
            self = .asked
        } else {
            return nil
        }
    }
}

extension CoreInteractor: LightDayReading {

    var lighterAsk: LighterAsk? { macrocycleManager.lighterAsk }

    /// Nil is all of it after all.
    func askForLighter(_ ask: LighterAsk?) {
        macrocycleManager.askForLighter(ask)
        refreshWidgetSnapshot()
    }

    /// Where the workout takes up again after a lighter day: its next time's first exercise, "Squat" and
    /// "100 kg × 6". Nil unless lighter was asked for, and where the next time is light as well.
    func wholeWorkout(after session: WorkoutSessionModel) async -> (exercise: String, detail: String)? {
        guard session.isDeload == true, let templateId = session.workoutTemplateId, let ask = lighterAsk,
              ask.covers(templateId: templateId, round: ask.round, mesocycleId: session.mesocycleId, now: session.dateCreated),
              let run = activeMesocycleRun else { return nil }
        let sessions = workoutSessions.filter { $0.id != session.id } + [session]
        let slots = MesocycleSchedule.progress(of: run, sessions: sessions).cycles.joined()
        guard let slot = slots.first(where: { $0.isOpenWorkout && $0.dayPlan.id == templateId }),
              lightDay(for: templateId, round: slot.cycleIndex + 1, of: run.mesocycle) == nil,
              let planned = try? await plannedSession(for: slot.dayPlan, in: run.mesocycle.id, microcycleIndex: slot.cycleIndex + 1),
              let first = planned.exercises.first else { return nil }
        var unit = getPreference(templateId: first.templateId)
        unit.weightUnit = first.weightUnit ?? unit.weightUnit
        return TodaysWorkoutCardPresenter.targetDetail(first.workingSets.first, mode: first.trackingMode, unit: unit).map { (first.name, $0) }
    }
}
