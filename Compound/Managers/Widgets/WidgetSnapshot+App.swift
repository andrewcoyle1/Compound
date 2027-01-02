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
        figure: BodyFigure = .man,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> WidgetSnapshot {
        func workout(on date: Date) -> TodaysWorkout? {
            MesocycleSchedule.todayItem(run: run, sessions: sessions, now: date, calendar: calendar).map {
                TodaysWorkout(item: $0, mesocycle: run?.mesocycle, sessions: sessions, figure: figure)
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

    /// The sets are this microcycle's own, cut as a deload cuts them, so the count is the one the
    /// tracker opens with.
    @MainActor
    init(item: MicrocycleWorkoutTemplateModelItem, mesocycle: Mesocycle?, sessions: [WorkoutSessionModel], figure: BodyFigure = .man) {
        let exercises = item.dayPlan.exercises
        let isDeload = item.cycleIndex.flatMap { cycle in
            mesocycle.map { MesocycleSchedule.isDeload(cycleIndex: cycle, of: $0) }
        } ?? false
        let sets = exercises.reduce(0) { total, exercise in
            let planned = max(exercise.setTargets(forMicrocycle: item.cycleIndex).count, 1)
            return total + (isDeload ? MesocycleDeload.setCount(from: planned) : planned)
        }
        // A deload is shorter than the workouts before it, so its time comes from its sets.
        let seconds = isDeload
            ? Double(sets) * TodaysWorkoutCardPresenter.minutesPerWorkingSet * 60
            : TodaysWorkoutCardPresenter.estimatedDuration(of: item.dayPlan, history: sessions)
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
            sessions: workoutSessionManager.workoutSessions,
            weeklyGoal: weeklyGoal
        )
        refreshDaySnapshot()
    }
}
