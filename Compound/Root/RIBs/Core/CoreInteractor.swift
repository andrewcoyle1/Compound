//
//  CoreInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 25/10/2025.
//

import Foundation
import UserNotifications
import UIKit
import HealthKit
import ActivityKit

enum CoreInteractorError: Error {
    case incompleteUserBuilder
}

@MainActor
struct CoreInteractor: GlobalInteractor {
    let keptLogs: KeptLogs
    let authManager: AuthManager
    let userManager: UserManager
    let abTestManager: ABTestManager
    let purchaseManager: PurchaseManager
    let exerciseModelManager: ExerciseModelManager
    let exerciseUnitPreferenceManager: ExerciseUnitPreferenceManager
    let workoutSettingsManager: WorkoutSettingsManager
    let foodLogSettingsManager: FoodLogSettingsManager
    let nutritionStrategySettingsManager: NutritionStrategySettingsManager
    let nutritionStrategyManager: NutritionStrategyManager
    let analyticsSettingsManager: AnalyticsSettingsManager
    let shortcutSettingsManager: ShortcutSettingsManager
    let exerciseSettingsManager: ExerciseSettingsManager
    let workoutTemplateManager: WorkoutTemplateManager
    let workoutSessionManager: WorkoutSessionManager
    let mesocycleManager: MesocycleManager
    let macrocycleManager: MacrocycleManager
    let gymProfileManager: GymProfileManager
    let foodManager: FoodManager
    let recipeTemplateManager: RecipeTemplateManager
    let nutritionManager: NutritionManager
    let mealLogManager: MealLogManager
    let pushManager: PushManager
    let aiManager: AIManager
    let logManager: LogManager
    let reportManager: ReportManager
    let healthKitManager: HealthKitManager
    let bodyMeasurementsManager: BodyMeasurementsManager
    let stepsManager: StepsManager
    let goalManager: GoalManager
    let imageUploadManager: ImageUploadManager
    #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
    let hkWorkoutManager: HKWorkoutManager
    let liveActivityManager: LiveActivityManager
    #endif
    let commentsManager: CommentsManager
    let activityNotificationManager: ActivityNotificationManager
    let stravaManager: StravaManager
    let coachManager: CoachManager
    let phoneCopyManager: PhoneCopyManager
    let openFoodFactsService: any OpenFoodFactsService
    let appState: AppState
    let dataPermissionManager: DataPermissionManager
    let whatsNewManager: WhatsNewManager
    let premiumEntitlementResolution: PremiumEntitlementResolution
    let hapticManager: HapticManager
    let soundEffectManager: SoundEffectManager
    // MARK: - Sharing
    let shareManager: ShareManager
    // MARK: - Challenges
    let challengeManager: ChallengeManager
    let friendStatusManager: FriendStatusManager
    let groupManager: GroupManager
    // MARK: - Invites
    let inviteManager: InviteManager
    // MARK: - ProgressPhotos
    let progressPhotoManager: ProgressPhotoManager
    let trainingPlanManager: TrainingPlanManager
    /// Shared by every copy of this struct, as the managers are.
    let remembered = RememberedFigures()

    // One line for each manager, as in `Dependencies.init`.
    // swiftlint:disable:next function_body_length
    init(container: DependencyContainer) {
        // Safe: Dependencies registers every one of these for every BuildConfiguration.
        self.keptLogs = container.resolve(KeptLogs.self)!
        self.authManager = container.resolve(AuthManager.self)!
        self.userManager = container.resolve(UserManager.self)!
        self.abTestManager = container.resolve(ABTestManager.self)!
        self.purchaseManager = container.resolve(PurchaseManager.self)!
        self.exerciseModelManager = container.resolve(ExerciseModelManager.self)!
        self.exerciseUnitPreferenceManager = container.resolve(ExerciseUnitPreferenceManager.self)!
        self.workoutSettingsManager = container.resolve(WorkoutSettingsManager.self)!
        self.foodLogSettingsManager = container.resolve(FoodLogSettingsManager.self)!
        self.nutritionStrategySettingsManager = container.resolve(NutritionStrategySettingsManager.self)!
        self.nutritionStrategyManager = container.resolve(NutritionStrategyManager.self)!
        self.analyticsSettingsManager = container.resolve(AnalyticsSettingsManager.self)!
        self.shortcutSettingsManager = container.resolve(ShortcutSettingsManager.self)!
        self.exerciseSettingsManager = container.resolve(ExerciseSettingsManager.self)!
        self.workoutTemplateManager = container.resolve(WorkoutTemplateManager.self)!
        self.workoutSessionManager = container.resolve(WorkoutSessionManager.self)!
        self.mesocycleManager = container.resolve(MesocycleManager.self)!
        self.macrocycleManager = container.resolve(MacrocycleManager.self)!
        self.gymProfileManager = container.resolve(GymProfileManager.self)!
        self.foodManager = container.resolve(FoodManager.self)!
        self.recipeTemplateManager = container.resolve(RecipeTemplateManager.self)!
        self.nutritionManager = container.resolve(NutritionManager.self)!
        self.mealLogManager = container.resolve(MealLogManager.self)!
        self.pushManager = container.resolve(PushManager.self)!
        self.aiManager = container.resolve(AIManager.self)!
        self.logManager = container.resolve(LogManager.self)!
        self.reportManager = container.resolve(ReportManager.self)!
        self.healthKitManager = container.resolve(HealthKitManager.self)!
        self.bodyMeasurementsManager = container.resolve(BodyMeasurementsManager.self)!
        self.stepsManager = container.resolve(StepsManager.self)!
        self.goalManager = container.resolve(GoalManager.self)!
        self.imageUploadManager = container.resolve(ImageUploadManager.self)!
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        self.hkWorkoutManager = container.resolve(HKWorkoutManager.self)!
        self.liveActivityManager = container.resolve(LiveActivityManager.self)!
        #endif
        self.commentsManager = container.resolve(CommentsManager.self)!
        self.activityNotificationManager = container.resolve(ActivityNotificationManager.self)!
        self.stravaManager = container.resolve(StravaManager.self)!
        self.coachManager = container.resolve(CoachManager.self)!
        self.phoneCopyManager = container.resolve(PhoneCopyManager.self)!
        self.openFoodFactsService = container.resolve(OpenFoodFactsServiceContainer.self)!.service
        self.appState = container.resolve(AppState.self)!
        self.dataPermissionManager = container.resolve(DataPermissionManager.self)!
        self.whatsNewManager = container.resolve(WhatsNewManager.self)!
        self.premiumEntitlementResolution = container.resolve(PremiumEntitlementResolution.self)!

        (self.hapticManager, self.soundEffectManager) = (container.resolve(HapticManager.self)!, container.resolve(SoundEffectManager.self)!)
        // MARK: - Sharing
        self.shareManager = container.resolve(ShareManager.self)!
        // MARK: - Challenges
        self.challengeManager = container.resolve(ChallengeManager.self)!
        self.friendStatusManager = container.resolve(FriendStatusManager.self)!
        self.groupManager = container.resolve(GroupManager.self)!
        // MARK: - Invites
        self.inviteManager = container.resolve(InviteManager.self)!
        // MARK: - ProgressPhotos
        self.progressPhotoManager = container.resolve(ProgressPhotoManager.self)!
        self.trainingPlanManager = container.resolve(TrainingPlanManager.self)!
    }

    // MARK: Shared

    func openKeptLogs() async {
        await keptLogs.open()
        LaunchClock.mark(.opened)
    }
    
    // One concurrent fan-out over every manager's sign-in. `async let` bindings have to be awaited
    // in the scope that declares them, so splitting this in two would mean either serialising the
    // sign-ins or threading twenty task handles through a carrier type — the same trade-off that
    // exempts `Dependencies.init`. Adding a manager adds two lines here, which is the cost of the
    // concurrency.
    // swiftlint:disable:next function_body_length
    func logIn(user: UserAuthInfo, isNewUser: Bool) async throws {
        try await userManager.signIn(auth: user, isNewUser: isNewUser)
        async let workoutSettingsSignIn: () = workoutSettingsManager.signIn(userId: user.uid, isNewUser: isNewUser)
        async let foodLogSettingsSignIn: () = foodLogSettingsManager.signIn(userId: user.uid, isNewUser: isNewUser)
        async let nutritionStrategySignIn: () = nutritionStrategySettingsManager.signIn(
            userId: user.uid, isNewUser: isNewUser
        )
        async let nutritionStrategyDataSignIn: () = nutritionStrategyManager.signIn(userId: user.uid)
        async let analyticsSettingsSignIn: () = analyticsSettingsManager.signIn(userId: user.uid, isNewUser: isNewUser)
        async let shortcutSettingsSignIn: () = shortcutSettingsManager.signIn(userId: user.uid, isNewUser: isNewUser)
        async let exerciseSettingsSignIn: () = exerciseSettingsManager.signIn(userId: user.uid)
        async let stepsSignIn: () = stepsManager.signIn(userId: user.uid, importSince: user.creationDate)
        async let workoutTemplatesSignIn: () = workoutTemplateManager.signIn()
        async let gymProfileSignIn: () = gymProfileManager.signIn()
        async let mesocycleSignIn: () = mesocycleManager.signIn(userId: user.uid)
        async let macrocycleSignIn: () = macrocycleManager.signIn()
        // Not `currentUser` directly: on a fresh install the listener has not delivered the
        // profile yet, and an empty list here left the feed and the circle empty until relaunch.
        let signedInUser = await userManager.currentUserOrFetched(userId: user.uid)
        let followingIds = signedInUser?.followingIds ?? []
        async let workoutSessionSignIn: () = workoutSessionManager.signIn(userId: user.uid, followingIds: followingIds)
        async let followingUsersSignIn: () = userManager.refreshFollowingUsers(followingIds: followingIds)
        async let exerciseSignIn: () = exerciseModelManager.signIn(userId: user.uid)
        async let recipeTemplatesSignIn: () = recipeTemplateManager.signIn()
        async let foodsSignIn: () = foodManager.signIn()
        async let nutritionSignIn: () = nutritionManager.signIn(dietPlanId: user.uid)
        async let mealLogSignIn: () = mealLogManager.signIn(userId: user.uid, importSince: user.creationDate)
        async let bodyMeasurementsSignIn: () = bodyMeasurementsManager.signIn(userId: user.uid)
        async let goalSignIn: () = goalManager.signIn(userId: user.uid, goalId: signedInUser?.submittedCurrentGoalId)
        async let trainingPlanSignIn: () = trainingPlanManager.signIn()

        try await workoutSettingsSignIn
        try await foodLogSettingsSignIn
        try await nutritionStrategySignIn
        try await nutritionStrategyDataSignIn
        try await analyticsSettingsSignIn
        try await shortcutSettingsSignIn
        await exerciseSettingsSignIn
        await mesocycleSignIn
        await macrocycleSignIn
        try await nutritionSignIn
        try await goalSignIn
        await stepsSignIn
        await workoutTemplatesSignIn
        await gymProfileSignIn
        await workoutSessionSignIn
        await followingUsersSignIn
        await exerciseSignIn
        await recipeTemplatesSignIn
        await foodsSignIn
        await mealLogSignIn
        await bodyMeasurementsSignIn
        await trainingPlanSignIn
        LaunchClock.mark(.listening)

        // Seed system content after all sync engines have started listening,
        // so local persistence is loaded and allExercises is populated before
        // workout templates try to resolve exercises by ID.
        try? await exerciseModelManager.seedExercisesIfNeeded()
        try? await workoutTemplateManager.seedWorkoutTemplatesIfNeeded(exercises: exerciseModelManager.allExercises)
        try? await mesocycleManager.seedMesocyclesIfNeeded(workouts: workoutTemplateManager.systemWorkoutTemplates)
        await migrateActiveMesocycleToMacrocycleIfNeeded()
        Task { await stampMachineBaseOnPastSessions() }
        // After the sessions and exercises: the upload queue is sent from them. Not awaited, so a
        // backlog going to Strava never holds up sign-in.
        Task { await stravaManager.signIn(userId: user.uid) }
        Task { await recordDataPermission() }
        Task { await coachManager.signIn() }
        // Once the sessions are in: the evening streak reminder reads this copy, and a new week may
        // have started since the last finish.
        Task { await recordWeeklyStreak() }

        // Signing out removed the token, and Firebase only announces one when it changes.
        Task {
            guard let token = await pushManager.currentToken(), auth?.uid == user.uid else { return }
            try? await saveUserFCMToken(token: token)
        }

        // A push tapped to launch the app waits for this point; see `PushManager.pendingDeepLink`.
        routePendingDeepLinkAfterLogIn()

        try await purchaseManager.logIn(userId: user.uid, userAttributes: .noneKept)
        // The one moment the store has definitively answered. Until this lands, `isPremium` cannot
        // tell "no subscription" from "no answer yet" and stays optimistic; if the store throws
        // (offline, most often) this line is skipped, `logIn` rethrows, and the caller retries — so
        // the question gets asked again rather than answered wrongly.
        premiumEntitlementResolution.markResolved()
        logManager.addUserProperties(dict: Utilities.offDeviceEventParameters, isHighPriority: false)

        activityNotificationManager.startListening(userId: user.uid)
        LaunchClock.mark(.signedIn)
    }

    func signOut() async throws {
        // While the rules still let this account write.
        if let token = pushManager.savedToken { try? await userManager.removeUserFCMToken(token) }
        try authManager.signOut()
        // Before anything is awaited, so that nobody is signed in again without being asked.
        dataPermissionManager.forget()
        leaveAccountOnDevice()
        // The connection stays with the account, on the server; this only forgets it here.
        stravaManager.signOut()
        coachManager.signOut()
        premiumEntitlementResolution.reset()
        userManager.signOut()
        stopListeningBeforeAccountDeletion()
        WidgetSnapshotStore.clear()
        // Last, and not a failure to sign out: the account is already gone from the app.
        try? await purchaseManager.logOut()
    }
    
    func deleteAccount() async throws {
        guard let auth else {
            throw AppError("Auth not found.")
        }
        
        var option: SignInOption = .anonymous
        if auth.authProviders.contains(.apple) {
            option = .apple
        } else if auth.authProviders.contains(.google), let clientId = Constants.firebaseAppClientId {
            option = .google(GIDClientID: clientId)
        }

        // First, because an app with nobody signed in makes a new account at once if it may.
        dataPermissionManager.holdBack()

        // Delete auth
        do {
            try await authManager.deleteAccountWithReauthentication(option: option, revokeToken: false) {
                // Must run inside this closure, before Auth is revoked and the rules shut the user out.
                // Only the user document is deleted here; the onUserDeleted Cloud Function deletes the
                // rest, so every listener is stopped first rather than left watching it disappear.
                leaveAccountOnDevice()
                stopListeningBeforeAccountDeletion()
                try await userManager.deleteCurrentUser(userId: auth.uid)
            }
        } catch {
            dataPermissionManager.stopHoldingBack()
            throw error
        }

        workoutSessionManager.forgetDraft(userId: auth.uid)
        mealLogManager.forgetDraft(userId: auth.uid)
        KeptMealPhotos(userId: auth.uid).removeAll()
        DeletedWorkouts(userId: auth.uid).removeAll()
        mesocycleManager.forgetEdits(userId: auth.uid)
        coachManager.forgetKeptQuestions(userId: auth.uid)

        // onUserDeleted revokes Compound at Strava and deletes the connection.
        stravaManager.signOut()
        coachManager.signOut()
        WidgetSnapshotStore.clear()

        // Delete Purchases (RevenueCat). Not a failure to delete: the account is already gone.
        try? await purchaseManager.logOut()
        
        // Delete logs (Mixpanel), then the permission, which stops them.
        logManager.deleteUserProfile()
        dataPermissionManager.forget()
    }
    
    /// Ends what the account left running on this device: its reminders, its push address and the
    /// Apple Health session and Live Activity of a workout under way.
    private func leaveAccountOnDevice() {
        pushManager.signOut()
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        if let session = activeSession {
            liveActivityManager.endLiveActivity(session: session, isCompleted: false)
            hkWorkoutManager.discardWorkout()
        }
        #endif
    }

    /// A template started on its own, outside any microcycle: the base targets.
    func startWorkout(for template: WorkoutTemplateModel, in mesocycleId: String?) async throws {
        try await startWorkout(for: template, in: mesocycleId, microcycleIndex: nil)
    }

    /// `microcycleIndex` is the 1-based microcycle the day belongs to, which picks each exercise's
    /// targets for that week; nil for a template started on its own.
    func startWorkout(for template: WorkoutTemplateModel, in mesocycleId: String?, microcycleIndex: Int?) async throws {
        let session = try await plannedSession(for: template, in: mesocycleId, microcycleIndex: microcycleIndex)
        try self.updateActiveSession(session)
        noteWorkoutStarted()
        #if !targetEnvironment(macCatalyst)
        hkWorkoutManager.startWorkout(workout: session)
        ensureLiveActivity(session: session)
        #endif
    }

    /// The session starting `template` would begin, prefilled as the tracker prefills it, without
    /// starting anything. Today's card reads its targets from this, so they are the tracker's own.
    func plannedSession(for template: WorkoutTemplateModel, in mesocycleId: String?, microcycleIndex: Int?) async throws -> WorkoutSessionModel {
        guard let userId = self.userId else { throw CoreError.noCurrentUser }
        // Each exercise as the library has it now: a template keeps the copy taken when it was
        // built, so equipment corrected since would never reach it.
        var template = template
        template.exercises = template.exercises.map { templateExercise in
            var templateExercise = templateExercise
            if let current = allExercises.first(where: { $0.id == templateExercise.exercise.id }) {
                templateExercise.exercise = current
            }
            return templateExercise
        }
        let gym = trainingGym(for: template)
        template = standingIn(template, in: mesocycleId, microcycleIndex: microcycleIndex)
        // The planner reads each exercise's base targets, so it is handed the week's: a set the
        // plan adds in week 2 gets a suggestion like the others.
        var week = template
        week.exercises = template.exercises.map { exercise in
            var exercise = exercise
            exercise.setTargets = exercise.setTargets(forMicrocycle: microcycleIndex)
            return exercise
        }
        var unitPreferences: [String: ExerciseUnitPreference] = [:]
        for exerciseModel in template.exercises {
            let preference = self.getPreference(templateId: exerciseModel.exercise.id)
            unitPreferences[exerciseModel.exercise.id] = preference
        }
        let previousSession = try await self.workoutSessionManager.getLastWorkoutSessionForTemplate(templateId: template.id)
        let prefill = await sessionPrefill(
            for: week,
            authorId: userId,
            mesocycleId: mesocycleId,
            loads: Self.sessionLoads(of: template, previous: previousSession, gym: gym, unitPreferences: unitPreferences)
        )

        return WorkoutSessionModel(
            authorId: userId,
            template: template,
            notes: nil,
            mesocycleId: mesocycleId,
            microcycleIndex: microcycleIndex,
            previousWorkoutSession: previousSession,
            gymProfile: gym,
            unitPreferences: unitPreferences,
            prefill: prefill,
            plansSets: workoutSettings.plansSets
        )
    }
    
    /// The equipment each exercise starts on, and its unit, as the session will choose them
    /// (`SessionLoadChoice`), so the suggestions are worked out on the same equipment.
    private static func sessionLoads(
        of template: WorkoutTemplateModel,
        previous: WorkoutSessionModel?,
        gym: GymProfileModel?,
        unitPreferences: [String: ExerciseUnitPreference]
    ) -> [SessionLoad] {
        template.exercises.enumerated().map { index, templateExercise in
            let exercise = templateExercise.exercise
            let occurrence = template.exercises[..<index].filter { $0.exercise.id == exercise.id }.count
            let chosen = SessionLoadChoice.variationId(
                among: exercise.equipmentVariations,
                previous: previous?.exercise(templateId: exercise.id, occurrence: occurrence),
                previousGymId: previous?.gymProfileId,
                gym: gym
            )
            let refs = exercise.equipmentVariations.first { $0.id == chosen }?.resistanceEquipment
            return SessionLoad(
                resistanceEquipment: refs,
                weightUnit: SessionLoadChoice.weightUnit(preference: unitPreferences[exercise.id], refs: refs, gym: gym)
            )
        }
    }

    /// A session with no template and no exercises; the tracker adds exercises as it goes.
    /// "Start Empty Workout" used to run the template wizard and save a template first.
    func startBlankWorkout() async throws {
        guard let userId = self.userId else { throw CoreError.noCurrentUser }
        let session = WorkoutSessionModel(authorId: userId, name: "Workout", dateCreated: .now, exercises: [])
        try self.updateActiveSession(session)
        noteWorkoutStarted()
        #if !targetEnvironment(macCatalyst)
        hkWorkoutManager.startWorkout(workout: session)
        ensureLiveActivity(session: session)
        #endif
    }

    func deleteActiveSession() throws {
        try workoutSessionManager.deleteActiveSession()
        noteWorkoutDiscarded()
#if !targetEnvironment(macCatalyst)
        hkWorkoutManager.discardWorkout()
        #endif
    }
                            
    func syncAllRemoteDataIfLoggedIn() async {
        NotificationCenter.default.post(name: Constants.remoteDataSyncDidComplete, object: nil)
    }
}

enum CoreError: LocalizedError { case noCurrentUser }
