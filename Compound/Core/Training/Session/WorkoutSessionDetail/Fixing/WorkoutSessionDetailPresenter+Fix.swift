//
//  WorkoutSessionDetailPresenter+Fix.swift
//  Compound
//
//  Every number in a finished workout is a button. Tapping one never saves; Save does, and Put It Back
//  follows it. Each fix is made to the newest copy of the workout, so a like that came in stays.
//

import SwiftUI

extension WorkoutSessionDetailPresenter {

    // MARK: - What the screen reads

    func units(for exercise: WorkoutExerciseModel) -> ExerciseUnitPreference {
        exercise.units(interactor.getPreference(templateId: exercise.templateId))
    }

    /// "80 × 8", "12", "0:45": a set in as few characters as say it, its unit left to the total and VoiceOver.
    func shortFigures(_ set: WorkoutSetModel, of exercise: WorkoutExerciseModel) -> String {
        let units = units(for: exercise)
        switch exercise.trackingMode {
        case .weightReps:
            let load = set.levelText ?? set.loadKg.map {
                UnitConversion.convertWeight($0, to: units.weightUnit).formatted(.number.precision(.fractionLength(0...2)))
            }
            let weight = Format.load(load, bands: set.bands)
            return [weight, set.reps?.formatted()].compactMap { $0 }.joined(separator: " × ")
        case .repsOnly:
            return set.reps?.formatted() ?? Format.placeholder
        case .timeOnly, .distanceTime:
            return spokenFigures(set, of: exercise)
        }
    }

    /// "80 kg × 8 reps", with every unit.
    func spokenFigures(_ set: WorkoutSetModel, of exercise: WorkoutExerciseModel) -> String {
        let units = units(for: exercise)
        return SetDetailRow(
            set: set,
            index: 0,
            trackingMode: exercise.trackingMode,
            weightUnit: units.weightUnit,
            distanceUnit: units.distanceUnit
        ).valueText ?? Format.placeholder
    }

    /// What was done of an exercise: a set never logged isn't in a finished workout.
    func loggedSets(of exercise: WorkoutExerciseModel) -> [WorkoutSetModel] {
        exercise.sets.filter { $0.completedAt != nil }
    }

    /// "Bench Press, set 1"
    func setTitle(_ set: WorkoutSetModel, of exercise: WorkoutExerciseModel) -> String {
        if set.isWarmup { return String(localized: "\(exercise.name), warm-up") }
        return String(localized: "\(exercise.name), set \(exercise.workingSetNumber(for: set))")
    }

    /// The total in the reader's own unit, whole.
    func volumeFigure(session: WorkoutSessionModel) -> String {
        let unit = interactor.currentUser?.submittedWeightUnitPreference ?? .kilograms
        return UnitConversion.convertWeight(totalVolume(session: session), to: unit).formatted(.number.precision(.fractionLength(0)))
    }

    var volumeUnit: String {
        (interactor.currentUser?.submittedWeightUnitPreference ?? .kilograms) == .pounds
            ? ExerciseWeightUnit.pounds.abbreviation
            : ExerciseWeightUnit.kilograms.abbreviation
    }

    /// Under the total: what a tap does, or what the last fix did to it.
    func totalDetail(session: WorkoutSessionModel) -> String {
        guard isAuthor(sessionAuthorId: session.authorId) else {
            return String(localized: "\(totalSets(session: session)) sets")
        }
        guard let before = fixing.done?.before else { return String(localized: "Tap any number to fix it") }
        return change(from: before, to: session) ?? String(localized: "It’s fixed")
    }

    /// "was 4,300, 160 less"; `nil` when the total is what it was.
    func change(from before: WorkoutSessionModel, to after: WorkoutSessionModel) -> String? {
        let old = volumeFigure(session: before)
        guard old != volumeFigure(session: after) else { return nil }
        let unit = interactor.currentUser?.submittedWeightUnitPreference ?? .kilograms
        let kilograms = totalVolume(session: after) - totalVolume(session: before)
        let difference = UnitConversion.convertWeight(abs(kilograms), to: unit).formatted(.number.precision(.fractionLength(0)))
        return kilograms < 0
            ? String(localized: "was \(old), \(difference) less")
            : String(localized: "was \(old), \(difference) more")
    }

    /// "Mon, Dec 28, 6:05 PM, 42 min"
    func whenText(session: WorkoutSessionModel) -> String {
        let start = session.dateCreated.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute())
        return [start, session.activeDuration.map(Self.lengthText)].compactMap { $0 }.joined(separator: ", ")
    }

    /// "42 min", "1 hr, 5 min"
    static func lengthText(_ seconds: TimeInterval) -> String {
        Duration.seconds(max(60, (seconds / 60).rounded() * 60))
            .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    // MARK: - One set

    func onSetPressed(_ set: WorkoutSetModel, in exerciseId: String) {
        interactor.playHaptic(option: .selection)
        fixing.draft = WorkoutFixState.Draft(exerciseId: exerciseId, set: set)
        fixing.typing = nil
        fixing.isAskingAboutSlip = false
        fixing.sheet = .set
    }

    func draftExercise(in session: WorkoutSessionModel) -> WorkoutExerciseModel? {
        fixing.draft.flatMap { draft in session.exercises.first { $0.id == draft.exerciseId } }
    }

    func rulers(in session: WorkoutSessionModel) -> [StageRuler] {
        setRulers(in: session)?.all(lastTime: nil) ?? []
    }

    func isAssisted(_ exercise: WorkoutExerciseModel) -> Bool {
        exercise.libraryModel(in: interactor.allExercises)?.isAssisted ?? false
    }

    private func setRulers(in session: WorkoutSessionModel) -> SetRulers? {
        guard let draft = fixing.draft, let exercise = draftExercise(in: session) else { return nil }
        let units = units(for: exercise)
        let library = exercise.libraryModel(in: interactor.allExercises)
        let gym = session.gymProfileId.flatMap { id in interactor.gymProfiles.first { $0.id == id } } ?? interactor.workoutGymProfile
        let step = WeightStepper.steps(for: exercise, profile: gym, unit: units.weightUnit)
        return SetRulers(
            set: draft.set,
            exercise: exercise,
            step: library?.isAssisted == true ? step.assisted(bodyweightOnly: library?.isBodyweight == true) : step,
            weightUnit: units.weightUnit,
            distanceUnit: units.distanceUnit
        )
    }

    func setFigure(_ metric: StageMetric, to value: Double, in session: WorkoutSessionModel) {
        guard let changed = setRulers(in: session)?.setting(metric, to: value) else { return }
        fixing.draft?.set = changed
        fixing.isAskingAboutSlip = false
    }

    func onStepPressed(_ ruler: StageRuler, by marks: Int, in session: WorkoutSessionModel) {
        let start = ruler.value ?? ruler.scale.range.lowerBound
        interactor.playHaptic(option: .selection)
        setFigure(ruler.metric, to: ruler.scale.value(at: ruler.scale.mark(for: start) + marks), in: session)
    }

    func onFigurePressed(_ ruler: StageRuler) {
        interactor.playHaptic(option: .selection)
        guard fixing.typing?.metric != ruler.metric else {
            fixing.typing = nil
            return
        }
        fixing.typing = WorkoutFixState.Typing(metric: ruler.metric, entry: SetTyping.entry(for: ruler))
    }

    func onKeypadChanged(_ entry: KeypadEntry, in session: WorkoutSessionModel) {
        guard let typing = fixing.typing, let exercise = draftExercise(in: session) else { return }
        fixing.typing?.entry = entry
        let isHelp = isAssisted(exercise) && (fixing.draft?.set.weightKg ?? 0) <= 0
        if let value = SetTyping.value(of: entry, metric: typing.metric, isHelp: isHelp) {
            setFigure(typing.metric, to: value, in: session)
        }
    }

    func onBandPressed(_ name: String) {
        guard var bands = fixing.draft.map({ $0.set.bands ?? [] }) else { return }
        if let index = bands.firstIndex(of: name) { bands.remove(at: index) } else { bands.append(name) }
        fixing.draft?.set.bands = bands.isEmpty ? nil : bands
    }

    func bands(in session: WorkoutSessionModel) -> [StageBand] {
        guard let rulers = setRulers(in: session) else { return [] }
        let used = rulers.set.bands ?? []
        return (rulers.step.bands + used.filter { !rulers.step.bands.contains($0) }).map { StageBand(name: $0, isOn: used.contains($0)) }
    }

    /// The workout as it would be with the draft saved.
    func preview(of session: WorkoutSessionModel) -> WorkoutSessionModel {
        var after = session
        writeDraft(into: &after)
        return after
    }

    private func writeDraft(into session: inout WorkoutSessionModel) {
        guard let draft = fixing.draft else { return }
        if draft.isNew {
            WorkoutFix.adding(draft.set, to: draft.exerciseId, of: &session)
        } else {
            WorkoutFix.replacing(draft.set, in: draft.exerciseId, of: &session)
        }
    }

    /// What saving the draft does to the author's best of that exercise.
    func bestChange(in session: WorkoutSessionModel) -> WorkoutBestChange? {
        guard let exercise = draftExercise(in: session) else { return nil }
        return WorkoutBestChange.make(
            of: exercise,
            before: session,
            after: preview(of: session),
            history: interactor.workoutSessions(authoredBy: session.authorId),
            unit: units(for: exercise).weightUnit
        )
    }

    /// The weight that was probably meant, when the one typed is ten times it: 80 for 800.
    func slipWeight(in session: WorkoutSessionModel) -> Double? {
        guard let draft = fixing.draft, let exercise = draftExercise(in: session),
              WorkoutBestChange.looksLikeASlip(
                draft.set, of: exercise, in: session, history: interactor.workoutSessions(authoredBy: session.authorId)
              )
        else { return nil }
        return rulers(in: session).first { $0.metric == .weight }?.value.map { $0 / 10 }
    }

    func onUseSlipWeight(_ weight: Double, in session: WorkoutSessionModel) {
        setFigure(.weight, to: weight, in: session)
        interactor.playHaptic(option: .selection)
    }

    func hasDraftChanges(in session: WorkoutSessionModel) -> Bool {
        guard let draft = fixing.draft else { return false }
        return draft.isNew || draftExercise(in: session)?.sets.first { $0.id == draft.set.id } != draft.set
    }

    /// Asks first about a weight that looks like a slip, once.
    func onSaveDraftPressed(session: Binding<WorkoutSessionModel>) {
        guard let draft = fixing.draft else { return }
        if !fixing.isAskingAboutSlip, slipWeight(in: session.wrappedValue) != nil {
            fixing.isAskingAboutSlip = true
            fixing.typing = nil
            interactor.playHaptic(option: .warning)
            return
        }
        apply(setId: draft.set.id, to: session) { self.writeDraft(into: &$0) }
        fixing.sheet = nil
    }

    func onRemoveSetPressed(session: Binding<WorkoutSessionModel>) {
        guard let draft = fixing.draft else { return }
        guard !WorkoutFix.isLastSet(draft.set.id, of: session.wrappedValue) else {
            fixing.sheet = .nothingLeft
            return
        }
        apply(to: session) { WorkoutFix.removing(draft.set.id, from: draft.exerciseId, of: &$0) }
        fixing.sheet = nil
    }

    // MARK: - A forgotten set

    func onForgottenSetPressed(session: WorkoutSessionModel, exerciseId: String? = nil) {
        interactor.playHaptic(option: .selection)
        fixing.typing = nil
        fixing.isAskingAboutSlip = false
        guard let first = exerciseId ?? session.exercises.last?.id else { return onAddExercisePressed() }
        onForgottenExercisePicked(first, in: session)
        fixing.sheet = .forgotten
    }

    /// Starts from the last set of that exercise.
    func onForgottenExercisePicked(_ exerciseId: String, in session: WorkoutSessionModel) {
        guard let exercise = session.exercises.first(where: { $0.id == exerciseId }),
              let set = WorkoutFix.nextSet(of: exercise, in: session) else { return }
        fixing.typing = nil
        fixing.draft = WorkoutFixState.Draft(exerciseId: exerciseId, set: set, isNew: true)
    }

    /// Goes at the end, and its sets are filled in on the rows they are logged on.
    func onForgottenExercisePressed() {
        fixing.isPickingExercise = false
        fixing.afterSheet = { [weak self] in self?.onAddExercisePressed() }
        fixing.sheet = nil
    }

    // MARK: - Another exercise

    func onWrongExercisePressed(_ exerciseId: String) {
        fixing.exerciseId = exerciseId
        fixing.sheet = .exercise
    }

    func fixedExercise(in session: WorkoutSessionModel) -> WorkoutExerciseModel? {
        fixing.exerciseId.flatMap { id in session.exercises.first { $0.id == id } }
    }

    /// Exercises for the same muscle measured the same way.
    func likelyExercises(for logged: WorkoutExerciseModel) -> [ExerciseModel] {
        let library = interactor.allExercises
        let muscles = logged.libraryModel(in: library)?.mainMuscles ?? []
        return Array(library.lazy.filter { !muscles.isDisjoint(with: $0.mainMuscles) && WorkoutFix.canBe($0, logged) }.prefix(6))
    }

    /// What the change does to its weights: "80 kg becomes 40 kg in each hand".
    func moveDetail(from logged: WorkoutExerciseModel, to exercise: ExerciseModel) -> String {
        let factor = WorkoutFix.weightFactor(from: logged, to: exercise)
        guard factor != 1, let load = logged.loggedWorkingSets.first?.loadKg else { return String(localized: "sets stay as they are") }
        let unit = units(for: logged).weightUnit
        let old = Format.weight(kg: load, unit: unit)
        let new = Format.weight(kg: load * factor, unit: unit)
        return factor < 1
            ? String(localized: "\(old) becomes \(new) in each hand")
            : String(localized: "\(old) in each hand becomes \(new)")
    }

    func onMoveSetsPressed(to exercise: ExerciseModel, session: Binding<WorkoutSessionModel>) {
        guard let exerciseId = fixing.exerciseId else { return }
        apply(to: session) { WorkoutFix.moving(exerciseId, to: exercise, of: &$0) }
        fixing.sheet = nil
    }

    /// Searches the whole library.
    func onSearchExercisesPressed() {
        fixing.isPickingExercise = true
        fixing.afterSheet = { [weak self] in self?.onAddExercisePressed() }
        fixing.sheet = nil
    }

    func onFixSheetDismissed() {
        let next = fixing.afterSheet
        fixing.afterSheet = nil
        next?()
    }

    /// The picker closed. Its exercise takes the sets that were logged as another one; otherwise it
    /// joins the workout, which opens for its sets to be filled in.
    func onExercisesPicked(session: Binding<WorkoutSessionModel>) {
        guard let picked = selectedExerciseModels.first else { return }
        guard fixing.isPickingExercise else {
            addSelectedExercises(session: session)
            enterEditMode(session: session.wrappedValue)
            return
        }
        fixing.isPickingExercise = false
        selectedExerciseModels.removeAll()
        guard let logged = fixedExercise(in: session.wrappedValue) else { return }
        guard WorkoutFix.canBe(picked.exercise, logged) else {
            router.showSimpleAlert(
                title: String(localized: "Measured Another Way"),
                subtitle: String(localized: "\(picked.exercise.name) can’t take the sets of \(logged.name). Add it as an exercise of its own instead.")
            )
            return
        }
        onMoveSetsPressed(to: picked.exercise, session: session)
    }

    // MARK: - The time

    func onTimePressed() {
        interactor.playHaptic(option: .selection)
        fixing.sheet = .time
    }

    func onSaveTimePressed(start: Date, duration: TimeInterval, session: Binding<WorkoutSessionModel>) {
        guard WorkoutFix.canStart(at: start, duration: duration, now: Date()) else { return }
        apply(to: session) {
            if start != $0.dateCreated { $0.updateStart(start) }
            if duration != $0.activeDuration { $0.updateDuration(duration) }
        }
        fixing.sheet = nil
    }

    /// The clock ran on long after the last set, and nobody has said that it really took that long.
    func looksLeftRunning(_ session: WorkoutSessionModel) -> Bool {
        isAuthor(sessionAuthorId: session.authorId)
            && WorkoutFix.durationToLastSet(session) != nil
            && !defaults.bool(forKey: Self.reallyTookKey(session.id))
    }

    func onLeftRunningPressed() { fixing.sheet = .leftRunning }

    func onCutPressed(session: Binding<WorkoutSessionModel>) {
        apply(to: session) {
            if let duration = WorkoutFix.durationToLastSet($0) { $0.updateDuration(duration) }
        }
        fixing.sheet = nil
    }

    func onReallyTookPressed(session: WorkoutSessionModel) {
        defaults.set(true, forKey: Self.reallyTookKey(session.id))
        fixing.sheet = nil
    }

    private static func reallyTookKey(_ sessionId: String) -> String { "workout_really_took_\(sessionId)" }

    // MARK: - Notes

    /// The workout's note, or one exercise's.
    func onNotePressed(exerciseId: String? = nil) {
        fixing.exerciseId = exerciseId
        fixing.sheet = .note
    }

    func note(in session: WorkoutSessionModel) -> String {
        (fixing.exerciseId == nil ? session.notes : fixedExercise(in: session)?.notes) ?? ""
    }

    func onSaveNotePressed(_ text: String, session: Binding<WorkoutSessionModel>) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let note = trimmed.isEmpty ? nil : trimmed
        let exerciseId = fixing.exerciseId
        apply(to: session) { session in
            guard let exerciseId else { return session.notes = note }
            guard let index = session.exercises.firstIndex(where: { $0.id == exerciseId }) else { return }
            session.exercises[index].notes = note
        }
        fixing.sheet = nil
    }

    // MARK: - Deleting

    func onDeleteAsked() { fixing.sheet = .delete }

    /// What goes with it, each in one line.
    func deleteConsequences(session: WorkoutSessionModel) -> [String] {
        let history = interactor.workoutSessions(authoredBy: session.authorId)
        var empty = session
        empty.updateExercises([])
        let bests = session.exercises.compactMap { exercise -> String? in
            let change = WorkoutBestChange.make(
                of: exercise, before: session, after: empty, history: history, unit: units(for: exercise).weightUnit
            )
            guard case .falls(let best)? = change else { return nil }
            return String(localized: "Your best \(exercise.name) goes back to \(best)")
        }
        return [
            String(localized: "\(totalSets(session: session)) sets and their totals"),
            session.likedByUserIds.isEmpty ? nil : String(localized: "\(session.likedByUserIds.count) cheers from friends")
        ].compactMap { $0 } + bests.prefix(3)
    }

    func onDeleteConfirmed(session: WorkoutSessionModel) {
        fixing.afterSheet = { [weak self] in self?.deleteSession(session: session) }
        fixing.sheet = nil
    }

    // MARK: - Saving

    /// Changes the newest copy of the workout and saves it on this device. The screen shows it at
    /// once; a save that fails puts the old one back.
    func apply(
        setId: String? = nil,
        to session: Binding<WorkoutSessionModel>,
        _ change: (inout WorkoutSessionModel) -> Void
    ) {
        guard isAuthor(sessionAuthorId: session.wrappedValue.authorId) else { return }
        let before = newestCopy(of: session.wrappedValue)
        var after = before
        change(&after)
        guard after != before else { return }
        write(after, over: before, to: session, done: WorkoutFixState.Done(before: before, setId: setId))
    }

    func onPutBackPressed(session: Binding<WorkoutSessionModel>) {
        guard let done = fixing.done else { return }
        let before = newestCopy(of: session.wrappedValue)
        var after = before
        WorkoutFix.puttingBack(done.before, in: &after)
        write(after, over: before, to: session, done: nil)
    }

    func newestCopy(of session: WorkoutSessionModel) -> WorkoutSessionModel {
        interactor.workoutSessions(authoredBy: session.authorId).first { $0.id == session.id } ?? session
    }

    private func write(
        _ after: WorkoutSessionModel,
        over before: WorkoutSessionModel,
        to session: Binding<WorkoutSessionModel>,
        done: WorkoutFixState.Done?
    ) {
        let previous = fixing.done
        session.wrappedValue = after
        fixing.done = done
        Task {
            interactor.trackEvent(event: Event.saveChangesStart)
            do {
                try await interactor.saveWorkoutSession(after)
                interactor.trackEvent(event: Event.saveChangesSuccess)
                interactor.playHaptic(option: .success)
                noteSaved(after)
                pushToStrava(after)
            } catch {
                session.wrappedValue = before
                fixing.done = previous
                interactor.trackEvent(event: Event.saveChangesFail(error: error))
                interactor.playHaptic(option: .error)
                router.showSimpleAlert(
                    title: String(localized: "Unable to Save Workout"),
                    subtitle: String(localized: "Unable to save the change. Please try again.")
                )
            }
        }
    }

    // MARK: - Again

    /// The workout this one can be done again from: the reader's own, else one made of its exercises.
    func templateToRepeat(_ session: WorkoutSessionModel) -> WorkoutTemplateModel? {
        if let id = session.workoutTemplateId, let own = interactor.allWorkoutTemplates.first(where: { $0.id == id }) { return own }
        guard let userId = interactor.currentUser?.userId else { return nil }
        return WorkoutSessionTemplateBuilder.template(
            from: session, availableExercises: interactor.allExercises, existingNames: [], authorId: userId
        )
    }

    func onDoItAgainPressed(session: WorkoutSessionModel) {
        guard let template = templateToRepeat(session) else { return }
        guard interactor.activeSession != nil else { return start(template) }
        router.showActiveWorkoutAlert(
            onResume: { [weak self] in Task { @MainActor in self?.router.showWorkoutTrackerView() } },
            onReplace: { [weak self] in
                Task { @MainActor in
                    do {
                        try self?.interactor.deleteActiveSession()
                        self?.start(template)
                    } catch {
                        self?.showCouldNotStart()
                    }
                }
            }
        )
    }

    private func start(_ template: WorkoutTemplateModel) {
        Task {
            do {
                try await interactor.startWorkout(for: template, in: nil)
                router.showWorkoutTrackerView()
            } catch {
                showCouldNotStart()
            }
        }
    }

    private func showCouldNotStart() {
        router.showSimpleAlert(title: String(localized: "Could Not Start Workout"), subtitle: String(localized: "Please try again."))
    }
}
