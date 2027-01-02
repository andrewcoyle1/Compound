//
//  WorkoutTrackerPresenter+LogButton.swift
//  Compound
//
//  The button at the foot of the tracker, read against the live session: what it does and says,
//  when a tap on it counts, the set it logs, and its names for Dynamic Type and Voice Control. The
//  rules are in `ActiveWorkout+PrimarySlot`.
//

import Foundation

extension WorkoutTrackerPresenter {

    /// What the bottom button does now.
    var primarySlot: ActiveWorkout.SlotAction? {
        ActiveWorkout.slotAction(
            next: nextLog,
            canFinish: primaryAction == .finish,
            isPaused: !isActive,
            startsClock: nextSet.map { startsClock($0.set, in: $0.exercise) } ?? false,
            holdingSetId: hold?.setId
        )
    }

    /// The set the button logs, by id: the open exercise's, its partner's, or the next exercise's.
    var nextLog: (exerciseId: String, setId: String)? {
        ActiveWorkout.nextLog(in: workoutSession.exercises, currentExerciseId: currentExercise?.id)
    }

    var nextSet: StageSet? {
        nextLog.flatMap { stageSet($0.setId, in: $0.exerciseId) }
    }

    func stageSet(_ setId: String, in exerciseId: String) -> StageSet? {
        guard let exercise = workoutSession.exercises.first(where: { $0.id == exerciseId }),
              let set = exercise.sets.first(where: { $0.id == setId }) else { return nil }
        return StageSet(exercise: exercise, set: set)
    }

    /// A timed set is held against the clock unless its time is typed.
    func startsClock(_ set: WorkoutSetModel, in exercise: WorkoutExerciseModel) -> Bool {
        (exercise.trackingMode == .timeOnly || set.isTimedPiece) && !stage.typedTimeSetIds.contains(set.id)
    }

    var primarySlotTitle: String {
        if stage.fixing != nil, primarySlot != .resume { return String(localized: "Save the Change") }
        switch primarySlot {
        case .resume?:
            return String(localized: "Resume")
        case .finish?:
            return isTenMinutesUp ? String(localized: "Finish Here") : String(localized: "Finish Workout")
        case .stopHold?:
            return String(localized: "Stop and Log")
        case .startHold?:
            return String(localized: "Start the Clock")
        case .log?:
            guard let next = nextSet else { return "" }
            if needsWeight {
                return next.exercise.levels == nil ? String(localized: "Pick a Weight First") : String(localized: "Pick a Level First")
            }
            return ActiveWorkout.logButtonTitle(
                for: next.set, in: next.exercise, exercises: workoutSession.exercises, openExerciseId: currentExercise?.id
            )
        case nil:
            return String(localized: "Find an Exercise")
        }
    }

    var primarySlotSymbol: String {
        if stage.fixing != nil, primarySlot != .resume { return Symbol.selected }
        switch primarySlot {
        case .resume?, .startHold?: return Symbol.start
        case .finish?: return Symbol.finish
        case .log?: return needsWeight ? Symbol.ruler : Symbol.selected
        case .stopHold?: return Symbol.selected
        case nil: return Symbol.search
        }
    }

    /// A weighted set with no weight, on an exercise never done before: there is nothing to log yet.
    /// Bands are a load of their own, and a movement that lifts the body can go without.
    var needsWeight: Bool {
        guard case .log? = primarySlot, let next = nextSet else { return false }
        return lacksWeight(next.set, in: next.exercise)
    }

    func lacksWeight(_ set: WorkoutSetModel, in exercise: WorkoutExerciseModel) -> Bool {
        guard exercise.trackingMode == .weightReps, set.weightKg == nil, set.level == nil, set.bands?.isEmpty != false else { return false }
        return exercise.libraryModel(in: interactor.allExercises)?.isBodyweight != true
            && weightStep(for: exercise).kind != .bands
    }

    var isPrimarySlotEnabled: Bool { stage.fixing != nil || !needsWeight }

    /// The bottom button. A tap in the 0.9 s after a log, or just after the button changed for
    /// another reason, is dropped: it was aimed at what the button was a moment ago.
    func onPrimarySlotPressed(at now: Date = Date()) {
        let action = primarySlot
        noteSlotAction(action, at: now)
        guard ActiveWorkout.acceptsTap(lastLogAt: lastLogAt, lastActionChangeAt: lastSlotActionChangeAt, now: now),
              isPrimarySlotEnabled else { return }
        if stage.fixing != nil, action != .resume { return onSaveFixPressed() }
        switch action {
        case let .log(exerciseId, setId)?:
            logSet(setId, in: exerciseId, at: now)
        case let .startHold(_, setId)?:
            startHold(setId, at: now)
        case let .stopHold(exerciseId, setId)?:
            stopHold(setId, in: exerciseId, at: now)
        case .finish?:
            onFinishPressed()
        case .resume?:
            onPauseResumePressed()
        case nil:
            onAddExercisePressed()
        }
        // Whatever the tap turned the button into is a change the next tap must wait out, even
        // before the view has drawn it.
        noteSlotAction(primarySlot, at: now)
    }

    /// The view reports every change of the button's action, including those nobody tapped for: a
    /// set logged from the Lock Screen, or a workout paused there.
    func onPrimarySlotChanged(_ action: ActiveWorkout.SlotAction?) {
        noteSlotAction(action, at: Date())
    }

    private func noteSlotAction(_ action: ActiveWorkout.SlotAction?, at now: Date) {
        guard action != lastSlotAction else { return }
        // The first action seen is where the screen starts, not a change.
        if lastSlotAction != nil { lastSlotActionChangeAt = now }
        lastSlotAction = action
    }

    // MARK: - The action

    /// When the running rest ends, while one runs.
    var runningRestEnd: Date? {
        interactor.restEndTime.flatMap { $0 > Date() ? $0 : nil }
    }

    var primaryAction: ActiveWorkoutAction? {
        ActiveWorkout.primaryAction(exercises: workoutSession.exercises, currentExerciseId: currentExercise?.id)
    }

    // MARK: - Holding

    func startHold(_ setId: String, at now: Date = Date()) {
        hold = ActiveWorkoutHold(setId: setId, startedAt: now)
        // Holding early ends the rest, as logging early does.
        if isRestActive { onSkipRestPressed() }
        interactor.playHaptic(option: .medium)
        interactor.trackEvent(event: Event.holdStarted)
    }

    private func stopHold(_ setId: String, in exerciseId: String, at now: Date) {
        guard let hold, hold.setId == setId, var set = stageSet(setId, in: exerciseId)?.set else { return }
        set.durationSec = hold.seconds(at: now)
        self.hold = nil
        updateSet(set, in: exerciseId)
        logSet(setId, in: exerciseId, source: "hold", at: now)
    }

    /// "Type It Instead": the clock goes, and the time is set by hand.
    func onTypeTimePressed() {
        guard let next = nextSet else { return }
        hold = nil
        stage.typedTimeSetIds.insert(next.set.id)
        stage.isAdjusting = true
        interactor.playHaptic(option: .selection)
    }

    /// The one way a set is logged on this screen, from the log button, a row's Done or the set
    /// keyboard. The rule (`ActiveWorkout.log`, shared with the Live Activity) checks it, stamps it
    /// and says how long to rest — the rules, or a rest set by hand on the row; this marks the
    /// moment, saves, starts the rest and lets smart progression re-suggest what is left.
    func logSet(_ setId: String, in exerciseId: String, customRestSeconds custom: Int? = nil, source: String = "log_button", at now: Date = Date()) {
        guard let exercise = workoutSession.exercises.first(where: { $0.id == exerciseId }) else { return }
        let settings = interactor.workoutSettings
        guard let outcome = ActiveWorkout.log(
            setId: setId,
            in: workoutSession,
            settings: settings,
            context: restContext(for: exercise),
            customRestSeconds: custom ?? customRestSeconds[setId],
            isAssisted: interactor.isAssisted(templateId: exercise.templateId),
            now: now
        ) else { return }
        if let problem = outcome.problem {
            interactor.playHaptic(option: .error)
            router.showSimpleAlert(title: String(localized: "Unable to Log Set"), subtitle: problem)
            return
        }
        guard let set = outcome.session.exercises.first(where: { $0.id == exerciseId })?.sets.first(where: { $0.id == setId })
        else { return }

        let interruptedRestEnd = runningRestEnd
        celebrate(set, in: exerciseId, of: outcome.session)
        lastLogAt = now
        if hold?.setId == setId { hold = nil }
        stage.settle()
        // Logged on another exercise, which the button named: that one opens.
        if !openMembers.contains(where: { $0.id == exerciseId }) { setFocus(exerciseId, reason: .logged) }
        updateSet(set, in: exerciseId)
        copyToRightSide(of: set, in: exerciseId)
        persistFocus(currentExercise?.id)

        let rest = outcome.restSeconds
        stage.justLogged = TrackerStage.JustLogged(
            setId: setId, restFollows: settings.useRestTimers && rest != nil, interruptedRestEnd: interruptedRestEnd
        )
        interactor.trackEvent(event: Event.setLogged(
            setId: setId,
            exerciseId: exerciseId,
            useRestTimers: settings.useRestTimers,
            restDurationSeconds: rest ?? 0,
            source: source
        ))
        if settings.useRestTimers, let rest {
            startRestTimer(durationSeconds: rest)
        } else if isRestActive {
            // Logged before the last rest was over, with none to follow: that rest is done with.
            cancelRestTimer()
        }
        applyLiveProgression(after: set, in: exerciseId)
    }

    /// The left's figures go to the right, unless the right has been given its own.
    private func copyToRightSide(of set: WorkoutSetModel, in exerciseId: String) {
        guard set.side == .left, let exercise = workoutSession.exercises.first(where: { $0.id == exerciseId }),
              let rightId = exercise.sets.pairedSetIds(for: set.id).last, rightId != set.id,
              var right = exercise.sets.first(where: { $0.id == rightId }), right.completedAt == nil,
              let filled = progressionBaseline[rightId], filled.weightKg == right.weightKg, filled.level == right.level, filled.reps == right.reps
        else { return }
        right.weightKg = set.weightKg
        right.level = set.level
        right.reps = set.reps
        right.durationSec = set.durationSec
        right.distanceMeters = set.distanceMeters
        right.bands = set.bands
        progressionBaseline[rightId] = SuggestedSet(weightKg: right.weightKg, reps: right.reps)
        progressionBaseline[rightId]?.level = right.level
        var updated = exercise
        updated.sets = exercise.sets.map { $0.id == rightId ? right : $0 }
        replaceExercise(updated)
    }

    // MARK: - Voice Control (a11y.md S5)

    /// What Voice Control answers to besides the title.
    var primarySlotInputLabels: [String] {
        switch primarySlot {
        case .log?, .stopHold?: [primarySlotTitle, String(localized: "Log set"), String(localized: "Log")]
        case .startHold?: [primarySlotTitle, String(localized: "Start")]
        case .finish?: [primarySlotTitle, String(localized: "Finish")]
        case .resume?: [primarySlotTitle, String(localized: "Resume Workout")]
        case nil: [primarySlotTitle]
        }
    }
}
