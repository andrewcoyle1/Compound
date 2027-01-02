//
//  WorkoutTrackerPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 21/10/2025.
//

import SwiftUI
import HealthKit

@Observable
@MainActor
class WorkoutTrackerPresenter {

    let interactor: WorkoutTrackerInteractor
    let router: WorkoutTrackerRouter

    /// How a failed save is retried. Injected so tests drive a schedule of milliseconds rather than
    /// waiting out the real one.
    let saveRetryBackoff: RetryBackoff

    /// The finishing work, kept so a retry still waiting its turn can be called off. It deliberately
    /// outlives this screen — the screen is dismissed before the save is even attempted — so
    /// something has to be able to stop it.
    var pendingFinishTask: Task<Void, Never>?

    // MARK: - State Properties
    var workoutSession: WorkoutSessionModel {
        didSet {
            saveWorkoutProgress()
            handleWorkoutSessionChange(from: oldValue)
            cancelRestIfRestedSetRemoved(comparedTo: oldValue)
        }
    }

    var pendingSelectedTemplates: [WorkoutTemplateExercise] = []

    var startTime: Date {
        self.workoutSession.dateCreated
    }
    
    var elapsedTime: TimeInterval = 0

    /// False while the workout is paused. The rest timer's owner keeps it, so a tracker reopened
    /// after being minimized still knows.
    var isActive: Bool {
#if !targetEnvironment(macCatalyst)
        interactor.isWorkoutActive
        #else
        true
        #endif
    }
    
    /// The exercise opened on the card, when it is not the one the workout is up to.
    var cardExerciseId: String?
    /// Up to when the screen has seen the session's logged sets: moved on by everything the screen
    /// does, not by saves made elsewhere, so a set logged after it came from the Live Activity.
    /// See `+Persistence` and `ActiveWorkout.receipt`.
    var lastSeenSetCompletion: Date?
    /// Rests set by hand on a row, by set id, so the log button rests as long as the row would.
    /// Kept in `ActiveWorkoutScreenState`, like the two below, so a minimise does not lose it.
    var customRestSeconds: [String: Int] = [:] {
        didSet { saveScreenState() }
    }
    /// Exercise template ids whose smart progression note has been dismissed this workout.
    var acknowledgedProgressionNotes: Set<String> = [] {
        didSet { saveScreenState() }
    }
    var workoutNotes = ""
    /// The tip over "Friends See It" has its place.
    var showsPrivateTip = false
    /// The set that just beat everything before it. See `+Wins`.
    var record: SetRecord?
    var currentExerciseIndex = 0
    /// Each exercise's bodyweight contribution by template id, read from the library on first use.
    @ObservationIgnored var bodyweightPercents: [String: Int] = [:]

    /// The exercise index to use for Live Activity updates — prefers the card's exercise
    /// over `currentExerciseIndex` so the widget reflects what the user is actually working on,
    /// even when `exerciseAutoNext` is off and `currentExerciseIndex` hasn't advanced.
    private var liveActivityExerciseIndex: Int {
        if let id = cardExerciseId,
           let idx = workoutSession.exercises.firstIndex(where: { $0.id == id }) {
            return idx
        }
        return currentExerciseIndex
    }
    
    /// What the user last did for each exercise on screen, keyed by `ActiveWorkout.historyKey`.
    ///
    /// Per exercise rather than per session because `previousWorkoutReference` is: two exercises
    /// of the same workout can resolve to different past sessions when one of them is new to the
    /// template. See `loadPreviousWorkoutSession()`.
    var previousExercises: [String: WorkoutExerciseModel] = [:]

    /// What smart progression decided for each exercise, keyed by `ActiveWorkout.historyKey`. Drives the hint
    /// in the exercise header. See `WorkoutTrackerPresenter+Progression`.
    var progressionSuggestions: [String: ProgressionSuggestion] = [:]

    /// What a ten-minute workout left out, read once its sets are done.
    var restOfWorkout: RestOfWorkout?

    /// The values the screen filled in for the user, per set id. A set that still holds these
    /// may be re-suggested live; one the user has edited may not.
    var progressionBaseline: [String: SuggestedSet] = [:] {
        didSet { saveScreenState() }
    }

    /// The warm-ups the app put there, by exercise id; `nil` until they are noted. See `+Warmups`.
    var autoWarmups: [String: AutoWarmups]? {
        didSet { saveScreenState() }
    }

    // Prevents handleWorkoutSessionChange from double-processing when updateSet() is the caller
    var isProcessingUpdateSet = false

    /// Set once this screen has left — finished, discarded, or told the workout ended elsewhere.
    /// A write after that would put an ended session back as the active one.
    var isDone = false
    /// The save waiting out its debounce. See `+Persistence`.
    @ObservationIgnored var savePath = WorkoutSavePath()
    /// The set being typed into and what it held before the first keystroke, carried onto its
    /// siblings when the edit is committed rather than on every key. See `+Editing`.
    @ObservationIgnored var pendingEdit: WorkoutSetModel?
    /// The `keyboardDidHideNotification` observer, kept to remove it on disappear.
    @ObservationIgnored var keyboardObserver: NSObjectProtocol?
    /// What the screen shows beyond the session itself. See `+Stage`.
    var stage = TrackerStage()
    /// The timed set being held, kept in the screen state so that leaving doesn't stop its clock.
    var hold: ActiveWorkoutHold? {
        didSet { saveScreenState() }
    }
    /// For the bottom button's rules (see `+LogButton`): when a set was last logged with it, the
    /// action last seen, and when that changed.
    @ObservationIgnored var lastLogAt: Date?
    @ObservationIgnored var lastSlotAction: ActiveWorkout.SlotAction?
    @ObservationIgnored var lastSlotActionChangeAt: Date?

    /// The window's undo manager and the set whose reps taps undo as one. See `+Correction`.
    @ObservationIgnored weak var undoManager: UndoManager?
    @ObservationIgnored var coalescingRepsSetId: String?

    // MARK: - Initialization
    
    init(
        interactor: WorkoutTrackerInteractor,
        router: WorkoutTrackerRouter,
        saveRetryBackoff: RetryBackoff = .workoutSave
    ) throws {
        self.interactor = interactor
        self.router = router
        self.saveRetryBackoff = saveRetryBackoff
        
        guard let session = interactor.activeSession else {
            throw WorkoutTrackerError.noActiveWorkout
        }
        
        self.workoutSession = Self.fillingMissingImages(session, from: interactor.allExercises)

        // A tracker rebuilt after a minimise carries on from the last one. Its baseline is the
        // one captured when the workout first opened: captured again now, a set edited before the
        // minimise would read as filled in, and live progression could overwrite it.
        let screenState = interactor.loadScreenState(sessionId: session.id)
        self.customRestSeconds = screenState.customRestSeconds
        self.acknowledgedProgressionNotes = screenState.acknowledgedNoteTemplateIds
        self.progressionBaseline = screenState.progressionBaseline
        self.hold = screenState.hold
        self.autoWarmups = screenState.autoWarmups
        if progressionBaseline.isEmpty {
            // Before anything the user does, so an edited set can be told from a filled-in one.
            captureProgressionBaseline()
        }
        
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        // Ensure an existing Live Activity is reused, otherwise start one
        self.interactor.ensureLiveActivity(
            session: workoutSession,
            isActive: isActive,
            currentExerciseIndex: currentExerciseIndex,
            restEndsAt: interactor.restEndTime
        )
        #endif
        
        applyWarmupSetting()
        
        syncCurrentExerciseIndexToFirstIncomplete(in: workoutSession.exercises)

        // Expand first incomplete exercise by default (fallback to first if all complete)
        if let idx = firstIncompleteExerciseIndex(in: workoutSession.exercises) {
            cardExerciseId = workoutSession.exercises[idx].id
        } else {
            cardExerciseId = workoutSession.exercises.first?.id
        }
        restoreFocus(from: screenState)
        captureAutoWarmups()
    }
    
    func saveScreenState() {
        interactor.saveScreenState(ActiveWorkoutScreenState(
            sessionId: workoutSession.id,
            acknowledgedNoteTemplateIds: acknowledgedProgressionNotes,
            progressionBaseline: progressionBaseline,
            customRestSeconds: customRestSeconds,
            lastSeenSetCompletion: lastSeenSetCompletion,
            hold: hold,
            autoWarmups: autoWarmups
        ))
    }
    
    // MARK: - Title

    var workoutDateText: String {
        workoutSession.dateCreated.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    /// The title's second line: the clock, or Paused while the workout is.
    func clockText(at date: Date) -> String {
        isActive ? elapsedTime(at: date) : String(localized: "Paused")
    }

    /// The workout clock at `date`, for the overview's ticking Elapsed Time. Paused time is left
    /// out, so the clock stands still while the workout is paused.
    func elapsedTime(at date: Date) -> String { Format.duration(elapsedSeconds(at: date)) }

    func elapsedSeconds(at date: Date) -> TimeInterval {
        #if !targetEnvironment(macCatalyst)
        max(0, date.timeIntervalSince(startTime) - interactor.totalPausedDuration(at: date))
        #else
        max(0, date.timeIntervalSince(startTime))
        #endif
    }

    // MARK: - Settings

    var showWorkoutTimer: Bool {
        interactor.workoutSettings.showWorkoutTimer
    }

    var showBodyweightContribution: Bool {
        interactor.workoutSettings.showBodyweightContribution
    }

    var showRIRTracking: Bool { interactor.workoutSettings.rirTracking }

    /// Gym Settings is offered only when the workout has a gym to show.
    var hasGymProfile: Bool {
        interactor.workoutGymProfile != nil
    }

    func onGymProfilePressed() {
        guard let gymProfile = interactor.workoutGymProfile else { return }
        interactor.trackEvent(event: Event.gymSettingsOpened)
        let delegate = GymProfileDelegate(gymProfile: gymProfile)
        router.showGymProfileView(delegate: delegate)
    }

    func onWorkoutSettingsPressed() {
        interactor.trackEvent(event: Event.workoutSettingsOpened)
        router.showWorkoutSettingsView(delegate: WorkoutSettingsDelegate())
    }

    // MARK: - Session setup

    private func applyWarmupSetting() {
        guard !interactor.workoutSettings.addSmartWarmUps else { return }
        var updated = workoutSession.exercises
        var changed = false
        for index in updated.indices {
            let before = updated[index].sets.count
            updated[index].sets.removeAll { $0.isWarmup && $0.completedAt == nil }
            if updated[index].sets.count != before {
                for jindex in updated[index].sets.indices { updated[index].sets[jindex].index = jindex + 1 }
                changed = true
            }
        }
        guard changed else { return }
        workoutSession.updateExercises(updated)
    }

    /// Images the session is missing, taken from the library (see `imageName(in:)`), so the card
    /// and the Live Activity have them. They are saved with the session's next change.
    static func fillingMissingImages(_ session: WorkoutSessionModel, from library: [ExerciseModel]) -> WorkoutSessionModel {
        let exercises = session.exercises.map { exercise in
            var exercise = exercise
            exercise.imageName = exercise.imageName(in: library)
            return exercise
        }
        guard exercises != session.exercises else { return session }
        var session = session
        session.updateExercises(exercises)
        return session
    }

    // MARK: - Helpers

    /// Pushes the current session state to the Live Activity. Six call sites previously
    /// repeated this `#if`-guarded block verbatim.
    func refreshLiveActivity() {
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        interactor.updateLiveActivity(params: LiveActivityUpdateParams(
            session: workoutSession,
            isActive: isActive,
            currentExerciseIndex: liveActivityExerciseIndex,
            restEndsAt: interactor.restEndTime
        ))
        #endif
    }

    private func firstIncompleteExerciseIndex(in exercises: [WorkoutExerciseModel]) -> Int? {
        exercises.firstIndex(where: { !$0.sets.isEmpty && !$0.sets.allSatisfy { $0.completedAt != nil } })
    }

    func syncCurrentExerciseIndexToFirstIncomplete(in exercises: [WorkoutExerciseModel]) {
        if let idx = firstIncompleteExerciseIndex(in: exercises) {
            currentExerciseIndex = idx
        } else {
            currentExerciseIndex = max(0, exercises.isEmpty ? 0 : exercises.count - 1)
        }
    }
}
