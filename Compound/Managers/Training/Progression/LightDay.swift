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
    /// The training plan has a light lift that day.
    case plan

    /// For this workout on this day alone, and it can be undone.
    var isForOneDay: Bool { self != .easyRound }

    var method: MethodInfo {
        switch self {
        case .easyRound: .mesocycleDeload
        case .asked, .plan: .lighterDay
        }
    }
}

/// "Make it lighter", for one workout on one day. The training plan's light lifts take the same shape, and are never saved.
struct LighterAsk: Codable, Equatable, Sendable {
    let day: Date
    let mesocycleId: String
    /// From 1.
    let round: Int
    let templateId: String
    /// "Do All of It": the workout whole, whatever the plan says.
    var isWhole: Bool?

    func covers(templateId: String, round: Int?, mesocycleId: String?, now: Date, calendar: Calendar = .current) -> Bool {
        self.templateId == templateId && self.round == round && self.mesocycleId == mesocycleId && calendar.isDate(day, inSameDayAs: now)
    }
}

@MainActor
protocol LightDayReading {
    /// What was asked for last, whichever day that was.
    var lighterAsk: LighterAsk? { get }
    /// The workouts that the training plan makes lighter today and tomorrow.
    var planLightWorkouts: [LighterAsk] { get }
}

extension LightDayReading {
    // For a conformer where nobody asks, and that knows of no plan.
    var lighterAsk: LighterAsk? { nil }
    var planLightWorkouts: [LighterAsk] { [] }

    /// Nil for a workout as planned. `round` is from 1, and nil for a workout started on its own.
    func lightDay(for templateId: String, round: Int?, of mesocycle: Mesocycle?, now: Date = Date(), calendar: Calendar = .current) -> LightDay? {
        LightDay(
            templateId: templateId, round: round, mesocycle: mesocycle, ask: lighterAsk, planned: planLightWorkouts, now: now, calendar: calendar
        )
    }

    /// A finished workout that was lighter for its day alone.
    func wasLighterForItsDay(_ session: WorkoutSessionModel) -> Bool {
        guard session.isDeload == true, let templateId = session.workoutTemplateId else { return false }
        return ([lighterAsk].compactMap { $0 } + planLightWorkouts).contains { light in
            light.isWhole != true
                && light.covers(templateId: templateId, round: light.round, mesocycleId: session.mesocycleId, now: session.dateCreated)
        }
    }
}

extension LightDay {
    /// An easy round comes first: it is light already, and asking changes nothing. What somebody asked for comes before the plan.
    init?(
        templateId: String, round: Int?, mesocycle: Mesocycle?, ask: LighterAsk?, planned: [LighterAsk] = [], now: Date, calendar: Calendar = .current
    ) {
        func covers(_ light: LighterAsk) -> Bool {
            light.covers(templateId: templateId, round: round, mesocycleId: mesocycle?.id, now: now, calendar: calendar)
        }
        if let round, let mesocycle, MesocycleSchedule.isDeload(cycleIndex: round, of: mesocycle) {
            self = .easyRound
        } else if let ask, covers(ask) {
            guard ask.isWhole != true else { return nil }
            self = .asked
        } else if planned.contains(where: covers) {
            self = .plan
        } else {
            return nil
        }
    }
}

extension CoreInteractor: LightDayReading {

    var lighterAsk: LighterAsk? { macrocycleManager.lighterAsk }
    var planLightWorkouts: [LighterAsk] { trainingPlanManager.lightWorkouts(of: activeMesocycleRun, sessions: workoutSessions) }

    func askForLighter(_ ask: LighterAsk?) {
        macrocycleManager.askForLighter(ask)
        refreshWidgetSnapshot()
    }

    /// Where the workout takes up again after a lighter day: its next time's first exercise, "Squat" and
    /// "100 kg × 6". Nil unless it was lighter for that day alone, and where the next time is light as well.
    func wholeWorkout(after session: WorkoutSessionModel) async -> (exercise: String, detail: String)? {
        guard wasLighterForItsDay(session), let templateId = session.workoutTemplateId, let run = activeMesocycleRun else { return nil }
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
