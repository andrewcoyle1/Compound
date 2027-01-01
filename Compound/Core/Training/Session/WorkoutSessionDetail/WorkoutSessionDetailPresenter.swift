//
//  WorkoutSessionDetailPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 21/10/2025.
//

import SwiftUI

@Observable
@MainActor
class WorkoutSessionDetailPresenter {
    let interactor: WorkoutSessionDetailInteractor
    let router: WorkoutSessionDetailRouter

    /// What is open over the workout while a number in it is put right (`+Fix`).
    var fixing = WorkoutFixState()

    private(set) var isEditMode = false

    /// Who logged this workout, once it is known. The header used to be handed `UserModel.mock`,
    /// so every session — including a stranger's from the feed — was shown as written by a
    /// fictional user, whose profile it opened on a tap.
    private(set) var author: UserModel?

    var isSaving: Bool = false
    var isLoading: Bool {
        isSaving
    }

    var selectedExerciseModels: [WorkoutTemplateExercise] = []

    /// Whether the signed-in user wrote this workout, and so may edit or delete it.
    ///
    /// Both sides are optional, and comparing them directly made a signed-out reader the author of
    /// an unattributed session, since `nil == nil`. Nobody owns a workout with no author.
    func isAuthor(sessionAuthorId: String?) -> Bool {
        guard let userId = interactor.currentUser?.userId, let sessionAuthorId else { return false }
        return userId == sessionAuthorId
    }

    /// A note is a reminder to the person who wrote it, so nobody else is shown one.
    func shownNote(_ note: String?, sessionAuthorId: String?) -> String? {
        guard let note, !note.isEmpty, isAuthor(sessionAuthorId: sessionAuthorId) else { return nil }
        return note
    }

    /// What was last written to the backend from this screen. A timing edit saves the whole
    /// session, so after one the screen has nothing unsaved even though it no longer matches what
    /// it opened with.
    private var lastSavedSession: WorkoutSessionModel?

    /// A fix saves the whole workout, so the screen has nothing unsaved after one.
    func noteSaved(_ session: WorkoutSessionModel) { lastSavedSession = session }

    func hasUnsavedChanges(session: WorkoutSessionModel, editedSession: WorkoutSessionModel) -> Bool {
        editedSession != (lastSavedSession ?? session)
    }

    /// The last page of the workout tracker rather than a screen browsed to: leaving it closes the
    /// tracker's cover, not just this page.
    private let isWorkoutSummary: Bool
    /// Where the Strava offer's answer is kept (`StravaOffer.answeredKey`), and which long workouts really took that long.
    let defaults: UserDefaults
    /// Where a deleted workout waits (`DeletedWorkouts`).
    private let deletedRoot: URL

    init(
        interactor: WorkoutSessionDetailInteractor,
        router: WorkoutSessionDetailRouter,
        isWorkoutSummary: Bool = false,
        defaults: UserDefaults = .standard,
        deletedRoot: URL = .applicationSupportDirectory
    ) {
        self.deletedRoot = deletedRoot
        self.interactor = interactor
        self.router = router
        self.isWorkoutSummary = isWorkoutSummary
        self.defaults = defaults
    }

    /// Read at display time, so a workout saved without its image is shown with it and left as it was.
    func imageName(for exercise: WorkoutExerciseModel) -> String? {
        exercise.imageName(in: interactor.allExercises)
    }

    func onViewAppear(delegate: WorkoutSessionDetailDelegate) {
        interactor.trackScreenEvent(event: Event.onAppear(delegate: delegate))
    }

    func onViewDisappear(delegate: WorkoutSessionDetailDelegate) {
        interactor.trackEvent(event: Event.onDisappear(delegate: delegate))
    }

    func loadAuthor(for session: WorkoutSessionModel) async {
        let authorId = session.authorId
        if let currentUser = interactor.currentUser, currentUser.userId == authorId {
            author = currentUser
            return
        }
        // An author who cannot be read stays unknown: no header is better than someone else's name.
        do {
            author = try await interactor.getUser(userId: authorId)
        } catch {
            author = nil
            interactor.trackEvent(event: Event.loadAuthorFail(error: error))
        }
    }

    /// The logged working sets, a left and a right counted once.
    func totalSets(session: WorkoutSessionModel) -> Int {
        session.loggedSetCount
    }

    /// At effective load: see `bodyweightContributionKg(for:)`.
    func totalVolume(session: WorkoutSessionModel) -> Double {
        session
            .exercises
            .flatMap { exercise in
                let contributionKg = bodyweightContributionKg(for: exercise)
                return exercise.loggedWorkingSets
                    .compactMap { BodyweightLoad.volumeKg(of: $0, contributionKg: contributionKg) }
            }
            .reduce(0.0, +)
    }

    /// The bodyweight each rep of `exercise` lifts, which its volume counts while the setting is on.
    /// Only on the reader's own workouts: this device knows no one else's bodyweight.
    private func bodyweightContributionKg(for exercise: WorkoutExerciseModel) -> Double? {
        guard interactor.workoutSettings.showBodyweightContribution,
              isAuthor(sessionAuthorId: exercise.authorId),
              let percent = interactor.allExercises.first(where: { $0.id == exercise.templateId })?.bodyWeightContribution
        else { return nil }
        // ponytail: today's bodyweight, not the session's, so an old workout's volume moves with
        // the scale; snapshot it onto the session if history must stay fixed.
        return BodyweightLoad.contributionKg(bodyweightKg: interactor.currentWeightKilograms, percent: percent)
    }

    /// Exercises are logged in different units, so the total is shown in the reader's own
    /// body-weight unit. Every set is stored in kilograms, so summing first and converting once is
    /// the same as converting each exercise. It used to be labelled kg whatever the user used.
    func volumeFormatted(session: WorkoutSessionModel) -> String {
        let volume = totalVolume(session: session)
        let unit = interactor.currentUser?.submittedWeightUnitPreference ?? .kilograms
        return volume > 0 ? Format.weight(kg: volume, unit: unit) : Format.placeholder
    }

    /// The weight unit this exercise is shown in.
    func weightUnit(for templateId: String) -> ExerciseWeightUnit {
        interactor.getPreference(templateId: templateId).weightUnit
    }

    /// The distance unit this exercise is shown in. Read-only, like `weightUnit(for:)`.
    func distanceUnit(for templateId: String) -> ExerciseDistanceUnit {
        interactor.getPreference(templateId: templateId).distanceUnit
    }

    /// The line under each exercise: its own working sets and volume, in the exercise's unit.
    /// It used to count the session's exercises as the sets and always said "kg".
    func exerciseSummary(_ exercise: WorkoutExerciseModel) -> String {
        let workingSets = exercise.loggedWorkingSets
        let unit = exercise.weightUnit ?? weightUnit(for: exercise.templateId)
        let contributionKg = bodyweightContributionKg(for: exercise)
        let volumeKg = workingSets
            .compactMap { BodyweightLoad.volumeKg(of: $0, contributionKg: contributionKg) }
            .reduce(0.0, +)
        return String(localized: "\(String(localized: "\(workingSets.pairedSetCount) sets")) · \(Format.weight(kg: volumeKg, unit: unit)) volume")
    }

    // MARK: - Edit Mode Actions

    /// Only the author edits. The rows that lead here were shown to everyone, so a reader of a
    /// friend's session from the feed could rewrite its start, duration or notes.
    func enterEditMode(session: WorkoutSessionModel) {
        guard isAuthor(sessionAuthorId: session.authorId) else { return }
        fixing.done = nil
        fixing.isPickingExercise = false
        isEditMode = true
    }

    /// Done on the workout summary: its plate goes on the week's bar, and the tracker goes with that page. A
    /// workout that isn't this week's has no bar, so the tracker goes now.
    func onDonePressed(session: WorkoutSessionModel) {
        let after = AfterWorkout(
            session: session,
            sessions: interactor.workoutSessions,
            goal: interactor.currentUser.map(CircleWeek.goal(for:)) ?? CircleWeek.defaultGoal,
            identity: interactor.trainingHabit?.identity,
            breaks: interactor.trainingBreaks
        )
        if let after {
            router.showAfterWorkoutView(delegate: AfterWorkoutDelegate(after: after))
        } else {
            router.dismissEnvironment()
        }
    }

    /// Leaves editing without saving. A pushed screen hides Back while editing, so this is the way
    /// out there; unsaved edits are asked about and then put back as they were.
    func onEndEditingPressed(initialSession: WorkoutSessionModel, session: Binding<WorkoutSessionModel>) {
        guard hasUnsavedChanges(session: initialSession, editedSession: session.wrappedValue) else {
            isEditMode = false
            return
        }
        let restored = lastSavedSession ?? initialSession
        router.showDiscardChangesDialog { [weak self] in
            Task { @MainActor in
                session.wrappedValue = restored
                self?.isEditMode = false
            }
        }
    }

    // MARK: - Timing

    var durationHours: Int = 1
    var durationMinutes: Int = 0

    /// The picker edits a copy. Nothing is written until the sheet's confirm button, and closing it
    /// leaves the session as it was.
    var startDate = Date()

    func onEditStartTimePressed(session: Binding<WorkoutSessionModel>) {
        guard isAuthor(sessionAuthorId: session.wrappedValue.authorId) else { return }
        startDate = session.wrappedValue.dateCreated
        router.showSessionStartTimeView(
            date: Binding(get: { self.startDate }, set: { self.startDate = $0 }),
            onSave: { self.onStartTimeChanged(self.startDate, session: session) }
        )
    }

    func onEditDurationPressed(session: Binding<WorkoutSessionModel>) {
        guard isAuthor(sessionAuthorId: session.wrappedValue.authorId) else { return }
        let current = session.wrappedValue
        let duration = current.activeDuration ?? 0
        durationHours = Int(duration) / 3600
        durationMinutes = (Int(duration) % 3600) / 60
        router.showSessionDurationView(
            hours: Binding(get: { self.durationHours }, set: { self.durationHours = $0 }),
            minutes: Binding(get: { self.durationMinutes }, set: { self.durationMinutes = $0 }),
            onSave: { self.onDurationConfirmed(session: session) }
        )
    }

    /// Both timing edits save from their sheet's confirm button rather than joining the
    /// exercise-editing flow — the user changed one field in a picker and expects it kept.
    func onStartTimeChanged(_ date: Date, session: Binding<WorkoutSessionModel>) {
        session.wrappedValue.updateStart(date)
        persistTimingChange(session.wrappedValue)
    }

    func onDurationConfirmed(session: Binding<WorkoutSessionModel>) {
        let seconds = TimeInterval(durationHours * 3600 + durationMinutes * 60)
        guard seconds > 0 else { return }
        session.wrappedValue.updateDuration(seconds)
        persistTimingChange(session.wrappedValue)
    }

    private func persistTimingChange(_ session: WorkoutSessionModel) {
        Task {
            interactor.trackEvent(event: Event.saveTimingStart)
            do {
                try await interactor.saveWorkoutSession(session)
                interactor.trackEvent(event: Event.saveTimingSuccess)
                lastSavedSession = session
                interactor.playHaptic(option: .success)
            } catch {
                interactor.trackEvent(event: Event.saveTimingFail(error: error))
                interactor.playHaptic(option: .error)
                router.showSimpleAlert(
                    title: String(localized: "Unable to Save Workout"),
                    subtitle: String(localized: "Unable to save the change. Please try again.")
                )
            }
        }
    }

    func saveChanges(initialSession: WorkoutSessionModel, session: Binding<WorkoutSessionModel>) async {
        router.showLoadingModal()
        isSaving = true
        defer {
            router.dismissModal()
            isSaving = false
        }

        do {
            // Update dateModified using the model's method
            guard initialSession != session.wrappedValue else {
                isEditMode = false
                return
            }
            session.wrappedValue.updateExercises(session.wrappedValue.exercises)

            interactor.trackEvent(event: Event.saveChangesStart)
            try await interactor.saveWorkoutSession(session.wrappedValue)
            interactor.trackEvent(event: Event.saveChangesSuccess)
            interactor.playHaptic(option: .success)

            // Stays on the screen, which already shows the saved workout. Leaving would return a
            // pushed session to its list, and the summary to the finished tracker behind it.
            lastSavedSession = session.wrappedValue
            isEditMode = false
            // The description lists the sets as well as the notes, so any saved edit can change it.
            pushToStrava(session.wrappedValue)
        } catch {
            interactor.trackEvent(event: Event.saveChangesFail(error: error))
            interactor.playHaptic(option: .error)
            router.showSimpleAlert(
                title: String(localized: "Unable to Save Workout"),
                subtitle: String(localized: "Unable to save changes. Please try again.")
            )
        }
    }

    // MARK: - Exercise Updates

    // Edit mode shows the tracker's own exercise rows, so sets are corrected the way they were
    // logged. The rows edit the session through their binding; these cover what they hand back.

    func setSupersetGroupId(session: Binding<WorkoutSessionModel>, _ groupId: String?, forExerciseId exerciseId: String) {
        guard let index = session.wrappedValue.exercises.firstIndex(where: { $0.id == exerciseId }) else { return }
        session.wrappedValue.exercises[index].supersetGroupId = groupId
    }

    /// An empty note clears it, as in the tracker.
    func updateExerciseNotes(session: Binding<WorkoutSessionModel>, _ notes: String, exerciseId: String) {
        guard let index = session.wrappedValue.exercises.firstIndex(where: { $0.id == exerciseId }) else { return }
        let trimmed = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        session.wrappedValue.exercises[index].notes = trimmed.isEmpty ? nil : trimmed
    }

    func updateExercise(session: Binding<WorkoutSessionModel>, at index: Int, with updated: WorkoutExerciseModel) {
        guard session.wrappedValue.exercises.indices.contains(index) else { return }

        var updatedExercises = session.wrappedValue.exercises
        updatedExercises[index] = updated
        session.wrappedValue.updateExercises(updatedExercises)
    }

    // MARK: - Exercise Management

    func deleteExercise(session: Binding<WorkoutSessionModel>, id: String) {

        var updatedExercises = session.wrappedValue.exercises
        updatedExercises.removeAll { $0.id == id }

        // Reindex remaining exercises
        for index in updatedExercises.indices {
            updatedExercises[index].index = index + 1
        }

        session.wrappedValue.updateExercises(updatedExercises)
    }

    /// A place earlier (-1) or later (1).
    func moveExercise(session: Binding<WorkoutSessionModel>, id: String, by places: Int) {
        var exercises = session.wrappedValue.exercises
        guard let from = exercises.firstIndex(where: { $0.id == id }), exercises.indices.contains(from + places) else { return }
        exercises.insert(exercises.remove(at: from), at: from + places)
        for index in exercises.indices {
            exercises[index].index = index + 1
        }
        interactor.playHaptic(option: .selection)
        session.wrappedValue.updateExercises(exercises)
    }

    func addSelectedExercises(session: Binding<WorkoutSessionModel>) {
        guard !selectedExerciseModels.isEmpty,
              let userId = interactor.currentUser?.userId else {
            return
        }

        var updated = session.wrappedValue.exercises
        let startIndex = updated.count

        for (offset, template) in selectedExerciseModels.enumerated() {
            let index = startIndex + offset + 1
            let mode = WorkoutSessionModel.trackingMode(for: template.exercise)
            let targetCount = max(template.setTargets.count, 1)
            // An exercise added to a finished session has no sets to read a side off yet, so the
            // exercise itself decides — the same call `WorkoutSessionModel` makes when it builds a
            // session from a template. Without it a single-arm row joins as sideless rows and can
            // never gain a side afterwards.
            let defaultSets = WorkoutSessionModel.defaultSets(
                trackingMode: mode,
                authorId: userId,
                targetCount: targetCount,
                perSide: WorkoutSessionModel.isPerSide(template.exercise)
            )
            let imageName = Constants.exerciseImageName(for: template.exercise)

            let newExercise = WorkoutExerciseModel(
                id: UUID().uuidString,
                authorId: userId,
                templateId: template.exercise.id,
                name: template.exercise.name,
                trackingMode: mode,
                index: index,
                notes: nil,
                imageName: imageName,
                sets: defaultSets,
                equipmentVariations: template.exercise.equipmentVariations
            )
            updated.append(newExercise)
        }

        session.wrappedValue.updateExercises(updated)
        selectedExerciseModels.removeAll()
    }

    // MARK: - Unit Preferences

    func getUnitPreference(for templateId: String) -> (weightUnit: ExerciseWeightUnit, distanceUnit: ExerciseDistanceUnit) {
        let preference = interactor.getPreference(templateId: templateId)
        return (weightUnit: preference.weightUnit, distanceUnit: preference.distanceUnit)
    }

    func updateWeightUnit(_ unit: ExerciseWeightUnit, for templateId: String) {
        interactor.setPreference(weightUnit: unit, distanceUnit: getUnitPreference(for: templateId).distanceUnit, for: templateId)
    }

    func updateDistanceUnit(_ unit: ExerciseDistanceUnit, for templateId: String) {
        interactor.setPreference(weightUnit: getUnitPreference(for: templateId).weightUnit, distanceUnit: unit, for: templateId)
    }

    // MARK: - Delete Session

    /// Dismisses only once the delete has landed, so a failure can still be shown on this screen.
    func deleteSession(session: WorkoutSessionModel) {
        Task {
            interactor.trackEvent(event: Event.deleteSessionStart)
            let deleted = DeletedWorkouts(userId: session.authorId, root: deletedRoot)
            do {
                // First, so that it can always be put back.
                try deleted.keep(newestCopy(of: session))
                try await interactor.deleteWorkoutSession(id: session.id)
                interactor.trackEvent(event: Event.deleteSessionSuccess)
                if isWorkoutSummary {
                    router.dismissEnvironment()
                } else {
                    router.dismissScreen()
                }
            } catch {
                deleted.remove(id: session.id)
                interactor.trackEvent(event: Event.deleteSessionFail(error: error))
                interactor.playHaptic(option: .error)
                router.showSimpleAlert(title: String(localized: "Unable to Delete Workout"), subtitle: String(localized: "Please try again."))
            }
        }
    }

    func onAddExercisePressed() {
        router.showExercisesPickerView(
            delegate: ExercisesPickerDelegate(
                addedExercises: Binding(
                    get: {
                        self.selectedExerciseModels
                    },
                    set: { newValue in
                        self.selectedExerciseModels = newValue
                    }
                )
            )
        )
    }

    // MARK: - Share Image

    /// First name and avatar of the author only, and no comments. The author may still be loading
    /// when this is tapped, in which case the card goes out without a name rather than waiting.
    func shareCardContent(session: WorkoutSessionModel) -> ShareCardContent {
        ShareCardContent.make(session: session, author: author, history: interactor.workoutSessions(authoredBy: session.authorId))
    }

    func onShareImagePressed(session: WorkoutSessionModel, format: WorkoutShareCardView.Format) {
        let content = shareCardContent(session: session)
        router.showLoadingModal()
        Task {
            let image = await ShareCardRenderer.renderCard(content, format: format)
            router.dismissModal()
            if let image {
                router.showShareSheet(items: [image])
            } else {
                router.showSimpleAlert(title: String(localized: "Unable to Create Image"), subtitle: String(localized: "Please try again."))
            }
        }
    }

    // MARK: - Strava

    /// The session's Strava activity, for its author. Read from the stored session: the summary
    /// opens before the upload has finished, and the id lands there, not on this screen's copy.
    func stravaLink(session: WorkoutSessionModel) -> URL? {
        guard isAuthor(sessionAuthorId: session.authorId),
              let id = storedStravaActivityId(session) else { return nil }
        return URL(string: "https://www.strava.com/activities/\(id)")
    }

    func onViewOnStravaPressed(session: WorkoutSessionModel) {
        interactor.trackEvent(event: Event.viewOnStrava(sessionId: session.id))
    }

    private func storedStravaActivityId(_ session: WorkoutSessionModel) -> Int? {
        interactor.workoutSessions(authoredBy: session.authorId).first { $0.id == session.id }?.stravaActivityId
            ?? session.stravaActivityId
    }

    /// Best-effort: the edit is saved in Compound either way, and Strava keeps the old description.
    func pushToStrava(_ session: WorkoutSessionModel) {
        guard interactor.stravaIsConnected, let activityId = storedStravaActivityId(session) else { return }
        Task {
            do {
                try await interactor.stravaUpdateActivity(activityId, from: session)
            } catch {
                interactor.trackEvent(event: Event.stravaUpdateFail(error: error))
            }
        }
    }

    // MARK: - Copy Link

    /// The session's public web page, absent where that page would refuse it — including while
    /// the author is still loading, since a private author's link would only 404.
    func webLink(session: WorkoutSessionModel) -> URL? {
        SessionWebLink.url(for: session, author: author)
    }

    func onCopyLinkPressed(_ link: URL, session: WorkoutSessionModel) {
        UIPasteboard.general.url = link
        interactor.playHaptic(option: .success)
        interactor.trackEvent(event: Event.copyLink(sessionId: session.id))
    }

}

extension WorkoutSessionDetailPresenter {
    enum Event: LoggableEvent {
        case onAppear(delegate: WorkoutSessionDetailDelegate)
        case onDisappear(delegate: WorkoutSessionDetailDelegate)
        case loadAuthorFail(error: Error)
        case saveTimingStart
        case saveTimingSuccess
        case saveTimingFail(error: Error)
        case saveChangesStart
        case saveChangesSuccess
        case saveChangesFail(error: Error)
        case deleteSessionStart
        case deleteSessionSuccess
        case deleteSessionFail(error: Error)
        case copyLink(sessionId: String)
        case viewOnStrava(sessionId: String)
        case stravaUpdateFail(error: Error)
        case stravaOfferShown
        case stravaOfferAccepted
        case stravaOfferDeclined

        var eventName: String {
            switch self {
            case .onAppear: return "WorkoutSessionDetailView_Appear"
            case .onDisappear: return "WorkoutSessionDetailView_Disappear"
            case .loadAuthorFail: return "WorkoutSessionDetailView_LoadAuthor_Fail"
            case .saveTimingStart: return "WorkoutSessionDetailView_SaveTiming_Start"
            case .saveTimingSuccess: return "WorkoutSessionDetailView_SaveTiming_Success"
            case .saveTimingFail: return "WorkoutSessionDetailView_SaveTiming_Fail"
            case .saveChangesStart: return "WorkoutSessionDetailView_SaveChanges_Start"
            case .saveChangesSuccess: return "WorkoutSessionDetailView_SaveChanges_Success"
            case .saveChangesFail: return "WorkoutSessionDetailView_SaveChanges_Fail"
            case .deleteSessionStart: return "WorkoutSessionDetailView_DeleteSession_Start"
            case .deleteSessionSuccess: return "WorkoutSessionDetailView_DeleteSession_Success"
            case .deleteSessionFail: return "WorkoutSessionDetailView_DeleteSession_Fail"
            case .copyLink: return "WorkoutSessionDetailView_CopyLink"
            case .viewOnStrava: return "WorkoutSessionDetailView_ViewOnStrava"
            case .stravaUpdateFail: return "WorkoutSessionDetailView_StravaUpdate_Fail"
            // Named as they were before the offer moved here, so its funnel reads on.
            case .stravaOfferShown: return "strava_offer_shown"
            case .stravaOfferAccepted: return "strava_offer_accepted"
            case .stravaOfferDeclined: return "strava_offer_declined"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear(let delegate), .onDisappear(let delegate):
                return ["session_id": delegate.initialSession.id, "is_workout_summary": delegate.isWorkoutSummary]
            case .loadAuthorFail(error: let error), .saveTimingFail(error: let error), .saveChangesFail(error: let error),
                 .deleteSessionFail(error: let error), .stravaUpdateFail(error: let error):
                return error.eventParameters
            case .copyLink(let sessionId), .viewOnStrava(let sessionId): return ["session_id": sessionId]
            default: return nil
            }
        }

        var type: LogType {
            switch self {
            case .saveTimingFail, .saveChangesFail, .deleteSessionFail: return .severe
            case .loadAuthorFail, .stravaUpdateFail: return .warning
            default: return .analytic
            }
        }
    }
}

// MARK: - Coach

extension WorkoutSessionDetailPresenter {
    /// The author's own workouts only: the coach reads the asker's data, never someone else's.
    func canAskCoach(session: WorkoutSessionModel) -> Bool {
        isAuthor(sessionAuthorId: session.authorId) && session.endedAt != nil
    }

    func onAskCoachPressed(session: WorkoutSessionModel) {
        guard canAskCoach(session: session) else { return }
        router.showCoach(context: CoachContext(kind: .session, id: session.id, title: session.name))
    }
}

// MARK: - Strava offer

extension WorkoutSessionDetailPresenter {

    /// The summary's one-time Strava offer (`StravaOffer`). Waits for the finished workout's save,
    /// which lands after this screen appears, for at most ten seconds; that also lets the screen
    /// finish appearing before a dialog goes over it. Run from the view's task, so leaving the
    /// summary cancels it.
    func onSummaryTask(session: WorkoutSessionModel) async {
        guard isWorkoutSummary, let userId = interactor.currentUser?.userId else { return }
        for _ in 0..<20 {
            do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
            if interactor.workoutSessions.contains(where: { $0.id == session.id }) { break }
        }
        let key = StravaOffer.answeredKey(userId: userId)
        guard StravaOffer.shouldOffer(
            finished: session,
            savedSessions: interactor.workoutSessions,
            isStravaConnected: interactor.stravaIsConnected,
            hasAnswered: defaults.bool(forKey: key)
        ) else { return }

        interactor.trackEvent(event: Event.stravaOfferShown)
        router.showConfirmationDialog(
            title: String(localized: "Upload Workouts to Strava?"),
            subtitle: String(localized: "Connect Strava and each workout you finish is added to it.")
        ) {
            AnyView(VStack {
                Button("Connect Strava") { self.onStravaOfferAnswered(connect: true, key: key) }
                Button("Not Now", role: .cancel) { self.onStravaOfferAnswered(connect: false, key: key) }
            })
        }
    }

    private func onStravaOfferAnswered(connect: Bool, key: String) {
        defaults.set(true, forKey: key)
        interactor.trackEvent(event: connect ? Event.stravaOfferAccepted : Event.stravaOfferDeclined)
        guard connect else { return }
        Task { await connectStrava() }
    }

    /// The same sign-in Profile › Integrations runs, with the same answers. The workout that
    /// prompted the offer finished before the connection existed, so it is queued now.
    private func connectStrava() async {
        do {
            try await interactor.stravaAuthenticate()
            _ = interactor.stravaQueueBackfill()
            await interactor.stravaSyncPendingUploads()
        } catch where SignInCancellation.isCancellation(error) {
            // Closing Strava's sign-in page is a choice, not a failed connection.
        } catch StravaError.missingUploadPermission {
            router.showSimpleAlert(
                title: String(localized: "Unable to Connect Strava"),
                subtitle: StravaError.missingUploadPermission.localizedDescription
            )
        } catch {
            router.showSimpleAlert(
                title: String(localized: "Unable to Connect Strava"),
                subtitle: String(localized: "Check your internet connection and try again.")
            )
        }
    }
}
