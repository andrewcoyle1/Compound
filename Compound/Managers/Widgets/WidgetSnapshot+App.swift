//
//  WidgetSnapshot+App.swift
//  Compound
//
//  The app's side of the home-screen widgets: building a `WidgetSnapshot` from the managers and
//  writing it to the App Group. Called whenever the app goes to the background, which catches
//  every change made in it, and straight away where a change can happen without the app ever
//  coming forward: a session finished from the Live Activity.
//

import Foundation

extension WidgetSnapshot {

    /// `sessions` is the reader's history, including a session that has just finished and may not
    /// have come back through the listener yet.
    @MainActor
    static func make(
        userId: String,
        run: MesocycleSchedule.Run?,
        sessions: [WorkoutSessionModel],
        weeklyGoal: Int,
        breaks: [TrainingBreak] = [],
        lighterAsk: LighterAsk? = nil,
        planLightWorkouts: [LighterAsk] = [],
        figure: BodyFigure = .man,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> WidgetSnapshot {
        func workout(on date: Date) -> TodaysWorkout? {
            MesocycleSchedule.todayItem(run: run, sessions: sessions, now: date, calendar: calendar).map { item in
                let light = LightDay(
                    templateId: item.dayPlan.id, round: item.cycleIndex, mesocycle: run?.mesocycle, ask: lighterAsk, planned: planLightWorkouts,
                    now: date, calendar: calendar
                )
                return TodaysWorkout(item: item, isLight: light != nil, sessions: sessions, figure: figure)
            }
        }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
        return WidgetSnapshot(
            todaysWorkout: workout(on: now),
            upcomingWorkout: tomorrow.flatMap(workout(on:)),
            day: calendar.startOfDay(for: now),
            currentStreak: WeeklyStreak.make(sessions: sessions, userId: userId, goal: weeklyGoal, breaks: breaks, now: now, calendar: calendar).weeks,
            sessionsThisWeek: CircleWeek.sessionCount(of: userId, inWeekOf: now, sessions: sessions, calendar: calendar),
            weeklyGoal: weeklyGoal,
            updatedAt: now
        )
    }
}

extension WidgetSnapshot.TodaysWorkout {

    /// The sets are this microcycle's own, cut on a light day, so the count is the one the
    /// tracker opens with.
    @MainActor
    init(item: MicrocycleWorkoutTemplateModelItem, isLight: Bool, sessions: [WorkoutSessionModel], figure: BodyFigure = .man) {
        let exercises = item.dayPlan.exercises
        let sets = exercises.reduce(0) { total, exercise in
            let planned = max(exercise.setTargets(forMicrocycle: item.cycleIndex).count, 1)
            return total + (isLight ? MesocycleDeload.setCount(from: planned) : planned)
        }
        let seconds = TodaysWorkoutCardPresenter.estimatedDuration(
            of: item.dayPlan, round: item.cycleIndex, isLight: isLight, history: sessions
        )
        self.init(
            name: item.dayPlan.name,
            exerciseCount: exercises.count,
            isRestDay: exercises.isEmpty,
            isCompleted: item.isCompleted,
            setCount: exercises.isEmpty ? nil : sets,
            minutes: exercises.isEmpty ? nil : TodaysWorkoutCardPresenter.aboutMinutes(seconds),
            // Only pictures the app ships: the widget cannot fetch one.
            imageNames: Array(exercises.compactMap { Constants.exerciseImageName(for: $0.exercise) }.filter { !$0.contains("/") }.prefix(4).map(figure.picture))
        )
    }
}

/// Builds from the managers' current state and writes it. Signed out writes nothing.
@MainActor
func refreshWidgetSnapshot(
    users: UserManager,
    mesocycles: MesocycleManager,
    macrocycles: MacrocycleManager?,
    trainingPlan: TrainingPlanManager?,
    sessions: [WorkoutSessionModel],
    weeklyGoal: Int? = nil
) {
    guard let user = users.currentUser else { return }
    let mesocycle = mesocycles.activeMesocycle(for: user)
    let run = macrocycles == nil
        ? mesocycle.map { MesocycleSchedule.legacyRun(mesocycle: $0, sessions: sessions) }
        : macrocycles?.run(for: mesocycle, sessions: sessions)
    WidgetSnapshotStore.write(.make(
        userId: user.userId,
        run: run,
        sessions: sessions,
        weeklyGoal: weeklyGoal ?? CircleWeek.goal(for: user),
        breaks: users.privateSettings.trainingBreaks ?? [],
        lighterAsk: macrocycles?.lighterAsk,
        planLightWorkouts: trainingPlan?.lightWorkouts(of: run, sessions: sessions) ?? [],
        figure: BodyFigure(user.submittedGender)
    ))
}

// MARK: - Widgets

extension CoreInteractor {

    /// After the goal is saved, before the listener brings the user document back, so the new goal
    /// is passed in rather than read.
    func refreshWidgetSnapshot(weeklyGoal: Int? = nil) {
        Compound.refreshWidgetSnapshot(
            users: userManager,
            mesocycles: mesocycleManager,
            macrocycles: macrocycleManager,
            trainingPlan: trainingPlanManager,
            sessions: workoutSessionManager.workoutSessions,
            weeklyGoal: weeklyGoal
        )
        refreshDaySnapshot()
    }
}
