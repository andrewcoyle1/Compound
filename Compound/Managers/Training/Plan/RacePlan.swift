//
//  RacePlan.swift
//  Compound
//

import Foundation

/// The plan being followed, with its weeks worked out, and before them the weeks already trained under the plans it replaced.
/// Those weeks are never written again, so they are read from the plan they belong to.
struct RacePlan: Equatable, Sendable {

    /// One plan's weeks, all worked out from its answers.
    private struct Written: Equatable, Sendable {
        let record: TrainingPlanRecord
        let season: TrainingSeason
        let settings: PlanSettings
    }

    struct Week: Equatable, Identifiable, Sendable {
        /// The plan it is from, and its place in it.
        let planId: String
        let index: Int
        let week: PlanWeek
        /// It is from a plan that this one replaced.
        let isEarlier: Bool

        var id: String { PlanWeekRecord.id(planId: planId, monday: week.monday) }
    }

    /// The plan being followed.
    let record: TrainingPlanRecord
    let weeks: [Week]
    let season: TrainingSeason
    private let written: [Written]

    /// Nil when the plan can't be read here, or has no weeks.
    init?(_ record: TrainingPlanRecord, earlier: [TrainingPlanRecord] = []) {
        guard let season = record.season, !season.weeks.isEmpty else { return nil }
        self.record = record
        self.season = season
        var written = [Written(record: record, season: season, settings: record.planSettings)]
        var weeks = Self.weeks(of: written[0], before: nil, isEarlier: false)
        for plan in earlier {
            guard let season = plan.season else { continue }
            let older = Written(record: plan, season: season, settings: plan.planSettings)
            let kept = Self.weeks(of: older, before: weeks.first?.week.monday, isEarlier: true)
            written.append(older)
            weeks = kept + weeks
        }
        self.weeks = weeks
        self.written = written
    }

    private static func weeks(of plan: Written, before monday: String?, isEarlier: Bool) -> [Week] {
        plan.season.weeks.enumerated()
            .filter { _, week in monday.map { week.monday < $0 } ?? true }
            .map { Week(planId: plan.record.id, index: $0, week: $1, isEarlier: isEarlier) }
    }

    /// It is for a race, rather than a year of training without one.
    var isForRace: Bool { !season.mainRaces.isEmpty }

    /// Whether its last race, or its year without one, is behind this day.
    func isOver(on day: String) -> Bool {
        isForRace ? nextRace(from: day) == nil : weeks.allSatisfy { $0.week.sunday < day }
    }

    // MARK: - Finding a week

    func week(of day: String) -> Week? {
        weeks.first { ($0.week.monday...$0.week.sunday).contains(day) }
    }

    /// The week to open on: this one, the first when the plan hasn't started, or the last once it is over.
    func place(on day: String) -> Int {
        weeks.firstIndex { $0.week.sunday >= day } ?? weeks.count - 1
    }

    /// The next race the plan is written for, from this day on.
    func nextRace(from day: String) -> SeasonRace? {
        season.mainRaces.filter { $0.day >= day }.min { $0.day < $1.day }
    }

    // MARK: - What a session is made of

    /// The workout of each session of a week as it is shown, by its place in the planned week. A session that was made easy
    /// or shorter for how someone is gets the workout of what it became.
    func workouts(of shown: [PlanMatches.Planned], in week: Week) -> [Int: PlanWorkout] {
        guard let plan = written.first(where: { $0.record.id == week.planId }) else { return [:] }
        // In the planned order, which the rules for a test week read.
        let ordered = shown.sorted { $0.index < $1.index }
        var weeks = plan.season.weeks
        weeks[week.index] = week.week.with(ordered.map(\.session))
        let workouts = weeks.workouts(ofWeek: week.index, settings: plan.settings)
        return Dictionary(uniqueKeysWithValues: zip(ordered, workouts).compactMap { planned, workout in
            workout.map { (planned.index, $0) }
        })
    }

    // MARK: - Writing it again

    /// The new plan to propose today. The thresholds and settings carry over; only the answers differ.
    func proposal(today: String, done: [DoneSession], states: [PlanWeekState]) -> PlanProposal? {
        guard let input = record.input else { return nil }
        return PlanProgress(
            answers: input, weeks: season.weeks, done: done, states: states, today: today, settings: record.planSettings
        ).proposal
    }
}

/// One week as the screens show it: what is planned, what was done, and why it isn't what the plan first said.
struct RacePlanWeek: Equatable {
    let week: RacePlan.Week
    let record: PlanWeekRecord?
    let matches: PlanMatches
    let workouts: [Int: PlanWorkout]
    let notes: [HealthNote]
    /// Swimming, riding and running, once how someone is has been taken into account.
    let plannedMinutes: Int

    init(
        _ week: RacePlan.Week,
        of plan: RacePlan,
        record: PlanWeekRecord?,
        sessions: [CardioSession],
        activities: [HealthActivity] = []
    ) {
        self.week = week
        self.record = record
        matches = PlanMatches(week: week.week, planId: week.planId, record: record, saved: sessions, activities: activities)
        workouts = plan.workouts(of: matches.planned, in: week)
        let adjusted = week.week.adjusted(for: record?.state.health ?? PlanHealth())
        notes = adjusted.notes
        plannedMinutes = adjusted.week.minutes
    }

    func planned(at index: Int) -> PlanMatches.Planned? {
        matches.planned.first { $0.index == index }
    }
}
