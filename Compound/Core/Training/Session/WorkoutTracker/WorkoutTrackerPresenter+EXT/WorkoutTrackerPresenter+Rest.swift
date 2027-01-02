//
//  WorkoutTrackerPresenter+Rest.swift
//  Compound
//
//  Everything the screen does about resting between sets: starting, extending, skipping and
//  calling off a rest, how long it is, and what happens when it runs out.
//

import SwiftUI

extension WorkoutTrackerPresenter {

    var restDurationSeconds: Int {
        interactor.workoutSettings.defaultRestDurationSeconds
    }

    var restEndTime: Date? {
        interactor.restEndTime
    }

    /// When the rest on screen began, for the inline timer's progress: the rest owner's, so a rest
    /// started from the Lock Screen or before a relaunch has one too.
    var restStartedAt: Date? {
        interactor.restStartedAt
    }

    var isRestActive: Bool {
        guard let end = interactor.restEndTime else { return false }
        return Date() < end
    }

    /// What the rest pill's "+15s" adds, the same step the Live Activity offers.
    static let restAdjustmentSeconds = 15

    /// Lengthens the running rest. Through `startRest`, like the Live Activity's +15s, so the
    /// timer, the shared end time and the activity all move together.
    func onAddRestTimePressed() {
        guard let end = restEndTime else { return }
        let remaining = Int(end.timeIntervalSinceNow.rounded(.up)) + Self.restAdjustmentSeconds
        #if !targetEnvironment(macCatalyst)
        interactor.startRest(durationSeconds: max(1, remaining), session: workoutSession, currentExerciseIndex: currentExerciseIndex)
        #endif
        interactor.trackEvent(event: Event.restExtended(seconds: Self.restAdjustmentSeconds))
    }

    /// Shortens the running rest. With no more than that left, it ends.
    func onTakeRestTimePressed() {
        guard let end = restEndTime else { return }
        let remaining = Int(end.timeIntervalSinceNow.rounded(.up)) - Self.restAdjustmentSeconds
        guard remaining > 0 else { return onSkipRestPressed() }
        #if !targetEnvironment(macCatalyst)
        interactor.startRest(durationSeconds: remaining, session: workoutSession, currentExerciseIndex: currentExerciseIndex)
        #endif
        interactor.trackEvent(event: Event.restExtended(seconds: -Self.restAdjustmentSeconds))
    }

    /// Takes up a rest that a set logged by mistake cut short.
    func resumeRest(until end: Date) {
        let remaining = Int(end.timeIntervalSinceNow.rounded(.up))
        guard interactor.workoutSettings.useRestTimers, remaining > 0 else { return }
        #if !targetEnvironment(macCatalyst)
        interactor.startRest(durationSeconds: remaining, session: workoutSession, currentExerciseIndex: currentExerciseIndex)
        #endif
    }

    func onSkipRestPressed() {
        interactor.trackEvent(event: Event.restSkipped)
        cancelRestTimer()
        // A skipped rest is over as surely as one that ran out.
        onRestEnded()
    }

    /// A rest follows the set logged last. Once that set is gone, deleted on its own or with its
    /// exercise, there is nothing left to rest from.
    func cancelRestIfRestedSetRemoved(comparedTo oldSession: WorkoutSessionModel) {
        guard restStartedAt != nil || interactor.restEndTime != nil,
              let rested = ActiveWorkout.latestCompletedSet(in: oldSession.exercises),
              !workoutSession.exercises.contains(where: { $0.sets.contains { $0.id == rested.id } })
        else { return }
        cancelRestTimer()
    }

    func cancelRestTimer() {
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        // Cancel in manager (will also update Live Activity, and forget when the rest began)
        interactor.cancelRest()
        #endif
    }

    /// Announces every rest that runs out while this screen is up. Driven from its own `.task` so
    /// the loop is cancelled when the screen goes away — an observer token outliving the presenter
    /// would announce rests for a workout nobody is looking at.
    func observeRestCompletions() async {
        for await _ in NotificationCenter.default.notifications(named: Constants.workoutRestDidComplete) {
            announceRestCompletion()
            announceRestOver()
            onRestEnded()
        }
    }

    /// Sound and vibration are asked for separately, so a user who wants one without the other in a
    /// quiet gym gets exactly that.
    func announceRestCompletion() {
        let settings = interactor.workoutSettings
        if settings.restTimerPlaySound {
            interactor.playSoundEffect(sound: .restComplete)
            JustNowLog.shared.add(.beeped)
        }
        // Its own pattern, and not a logged set's: the two land moments apart, and one pattern per event is how a
        // user tells them apart without looking.
        if settings.restTimerVibrate {
            interactor.playHaptic(option: LittleWin.restOver.haptic)
            JustNowLog.shared.add(.buzzed)
        }
    }

    func startRestTimer(durationSeconds: Int = 0) {
        let duration = durationSeconds > 0 ? durationSeconds : restDurationSeconds
        // Preparing is idempotent, and doing it as the rest starts means the players are loaded by
        // the time it ends rather than being built during the moment they are wanted.
        if interactor.workoutSettings.restTimerPlaySound {
            interactor.prepareSoundEffect(sound: .restComplete, simultaneousPlayers: 1)
        }
        interactor.trackEvent(event: Event.startRestTimerCalled(inputDuration: durationSeconds, resolvedDuration: duration))
        #if !targetEnvironment(macCatalyst)
        interactor.startRest(durationSeconds: duration, session: workoutSession, currentExerciseIndex: currentExerciseIndex)
        #endif
        interactor.trackEvent(event: Event.startRestTimerAfterCall(restEndTime: interactor.restEndTime))
        // The rest-over alert, the Live Activity's or the notification, is scheduled by the rest
        // timer's owner, so the +15s, skip, finish and discard that follow can move or withdraw it.
    }

    /// A rest set by hand on a row, or cleared: the log button and the Live Activity rest as long.
    func onCustomRestChanged(setId: String, seconds: Int?) {
        customRestSeconds[setId] = seconds
    }

    /// The rest after logging `set`, by the rules across the whole workout, or a rest set by hand
    /// on its row. `nil` for none.
    func restAfterLogging(_ set: WorkoutSetModel, in exercise: WorkoutExerciseModel, customRestSeconds custom: Int? = nil) -> Int? {
        RestDurationRules.restAfterCompleting(
            set,
            in: exercise,
            workout: workoutSession.exercises,
            settings: interactor.workoutSettings,
            context: restContext(for: exercise),
            customRestSeconds: custom ?? customRestSeconds[set.id]
        )
    }

    func restContext(for exercise: WorkoutExerciseModel) -> RestDurationRules.ExerciseContext {
        RestDurationRules.ExerciseContext(
            restOverrideSeconds: interactor.exerciseRestOverride(for: exercise.templateId),
            exerciseTypeRawValue: exercise.libraryModel(in: interactor.allExercises)?.type?.rawValue,
            planRestSeconds: exercise.restSeconds
        )
    }

    /// Undoing the set a rest follows calls the rest off: there is nothing to rest from.
    func cancelRestIfUndone(comparedTo oldSession: WorkoutSessionModel) {
        guard restStartedAt != nil || interactor.restEndTime != nil,
              let rested = ActiveWorkout.latestCompletedSet(in: oldSession.exercises),
              workoutSession.exercises.contains(where: { $0.sets.contains { $0.id == rested.id && $0.completedAt == nil } })
        else { return }
        cancelRestTimer()
    }
}
