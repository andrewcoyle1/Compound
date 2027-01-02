//
//  AppViewForUITesting.swift
//  Compound
//
//  Created by Andrew Coyle on 29/01/2026.
//

import SwiftUI

/// The root under `UI_TESTING`. A `STARTSCREEN_*` launch argument opens one flow directly on
/// its own router, signed in to the mock scenario the way `AppView` would be, so a UI test does
/// not have to walk the tab bar to reach it.
struct AppViewForUITesting: View {

    /// Read once. `WorkoutSessionModel.mock` makes new set ids on every read, and the screen is
    /// rebuilt on every redraw, so the session being edited never matched the one it started from
    /// and Save was enabled before anything changed.
    private static let sessionDetailMock = WorkoutSessionModel.mock

    /// An empty plate at dinner time, whenever the test runs.
    private static let newDinner: MealLogModel = {
        let date = Calendar.current.date(bySettingHour: 19, minute: 0, second: 0, of: .now) ?? .now
        return MealLogModel(authorId: UserModel.mock.userId, dayKey: date.dayKey, date: date, items: [])
    }()
    
    var container: DependencyContainer
    
    private var interactor: CoreInteractor {
        CoreInteractor(container: container)
    }

    private var builder: CoreBuilder {
        CoreBuilder(interactor: interactor)
    }
    
    private func processInfoContains(_ value: String) -> Bool {
        ProcessInfo.processInfo.arguments.contains(value)
    }

    var body: some View {
        if processInfoContains("STARTSCREEN_CREATE_EXERCISE") {
            startScreen { builder.createExerciseView(router: $0) }
        } else if processInfoContains("STARTSCREEN_CREATE_WORKOUT") {
            startScreen { builder.createWorkoutView(router: $0, delegate: CreateWorkoutDelegate()) }
        } else if processInfoContains("STARTSCREEN_CREATE_PROGRAM") {
            startScreen { builder.createMesocycleView(router: $0, delegate: CreateMesocycleDelegate()) }
        } else if processInfoContains("STARTSCREEN_SOCIAL_PROFILE") {
            startScreen { builder.socialProfileView(router: $0, delegate: SocialProfileDelegate(user: UserModel.mocks[2])) }
        } else if processInfoContains("STARTSCREEN_COMMENTS") {
            // The shipped mock comments all sit on "session-1".
            let session = WorkoutSessionModel.mocks.first { $0.id == "session-1" } ?? .mock
            startScreen { builder.commentsView(router: $0, delegate: CommentsDelegate(session: session)) }
        } else if processInfoContains("STARTSCREEN_OWN_PROFILE") {
            startScreen { builder.socialProfileView(router: $0, delegate: SocialProfileDelegate(user: UserModel.mocks[0])) }
        } else if processInfoContains("STARTSCREEN_NOTIFICATIONS") {
            startScreen { builder.notificationsView(router: $0) }
        } else if processInfoContains("STARTSCREEN_NOTIFICATION_SETTINGS") {
            startScreen { builder.notificationSettingsView(delegate: NotificationSettingsDelegate(), router: $0) }
        } else if processInfoContains("STARTSCREEN_USERNAME") {
            startScreen { builder.editUsernameView(router: $0) }
        } else if processInfoContains("STARTSCREEN_SHARED_ITEM") {
            // MARK: - Sharing
            startScreen { builder.sharedItemView(router: $0, delegate: SharedItemDelegate(share: ShareModel.mocks[0], senderName: "Alice")) }
        } else if processInfoContains("STARTSCREEN_SHARE_CARD") {
            // The card alone, full screen, for a screenshot. Later mock sessions carry records.
            WorkoutShareCardView(content: .preview, format: .story)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.black)
        } else if let screen = challengesScreen {
            // MARK: - Challenges
            startScreen { screen($0) }
        } else if let screen = momentScreen {
            startScreen { screen($0) }
        } else if let screen = progressPhotosScreen {
            // MARK: - ProgressPhotos
            startScreen { screen($0) }
        } else if let screen = screenDeckScreen {
            // MARK: - ScreenDeck
            if ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("STARTSCREEN_TAB_") }) {
                tabRoot { screen($0) }
            } else {
                startScreen { screen($0) }
            }
        } else {
            builder.build()
        }
    }

    /// The tab bar is the root in the app, with a stack in each tab and none round them. In a cover's stack the
    /// tabs lose their titles and buttons.
    private func tabRoot<Screen: View>(@ViewBuilder _ screen: @escaping (AnyRouter) -> Screen) -> some View {
        RouterView(addNavigationStack: false) { router in
            SignedInRoot(interactor: interactor) { screen(router) }
        }
    }

    /// The flows are covers in the app, so they are presented as covers here too: a flow mounted
    /// as the root could not dismiss itself. The sign-in `AppView` performs at launch has already
    /// happened by the time a cover opens in the app; here nothing else does it.
    private func startScreen<Screen: View>(@ViewBuilder _ screen: @escaping (AnyRouter) -> Screen) -> some View {
        RouterView { router in
            Color.clear
                .task {
                    await interactor.prepareForUITesting()
                    router.showScreen(.fullScreenCover) { router in
                        screen(router)
                            .defaultScrollAnchor(processInfoContains("SCROLLED_TO_END") ? .bottomLeading : nil, for: .initialOffset)
                    }
                }
        }
    }
}

private struct SignedInRoot<Content: View>: View {
    let interactor: CoreInteractor
    @ViewBuilder let content: Content
    @State private var isReady = false

    var body: some View {
        if isReady {
            content
        } else {
            Color.clear.task {
                await interactor.prepareForUITesting()
                isReady = true
            }
        }
    }
}

private extension CoreInteractor {
    func prepareForUITesting() async {
        if let auth {
            try? await logIn(user: auth, isNewUser: false)
        }
    }
}

// MARK: - ScreenDeck

/// One `STARTSCREEN_*` argument per top-level and major detail screen, for the screenshot deck.
/// `scripts/screenshots.sh` finds every argument by grepping this file for `"STARTSCREEN_`, so a
/// new entry here (or a new branch above) is picked up by the next run without touching the script.
extension AppViewForUITesting {

    /// The gallery isn't in a release build, though this file is.
    private static func plates(_ page: String) -> AnyView {
        #if MOCK || DEBUG
        PlateGallery(page: PlateGallery.Page(rawValue: page) ?? .cards).any()
        #else
        EmptyView().any()
        #endif
    }

    private var screenDeckScreen: ((AnyRouter) -> AnyView)? {
        let arguments = ProcessInfo.processInfo.arguments
        return screenDeck.first { arguments.contains($0.argument) }?.screen
    }

    /// The whole tab bar, with a six-day plan and enough eaten today that Training and Nutrition scroll:
    /// the bar only collapses then.
    private func tabBar(_ router: AnyRouter, opensOn tab: DeepLink.Tab = .today) -> some View {
        let interactor = interactor
        return builder.tabBarView(router: router)
            .task {
                DeepLink.tab(tab).post()
                if var plan = interactor.activeMesocycle {
                    plan.workoutTemplates = Array(WorkoutTemplateModel.mocks.prefix(6))
                    try? await interactor.saveMesocycle(mesocycle: plan)
                }
                let snack = MealItemModel(
                    itemId: "strawberries", sourceType: .ingredient, sourceId: "strawberries", displayName: "Strawberries",
                    amount: 50, unit: "g", resolvedGrams: 50, nutrients: [.calories: 16, .protein: 0.3, .carbs: 3.8, .fatTotal: 0.2]
                )
                guard let userId = interactor.auth?.uid else { return }
                for hour in 5...8 {
                    let date = Calendar.current.startOfDay(for: .now).addingTimeInterval(TimeInterval(hour) * 3600)
                    try? await interactor.addMeal(MealLogModel(mealId: "snack-\(hour)", authorId: userId, dayKey: date.dayKey, date: date, items: [snack]))
                }
            }
    }

    private var screenDeck: [(argument: String, screen: (AnyRouter) -> AnyView)] {
        let builder = builder
        let interactor = interactor
        return [
            ("STARTSCREEN_TODAY", { builder.todayView(router: $0, delegate: TodayDelegate()).any() }),
            ("STARTSCREEN_TODAY_WORKOUT", { builder.todayView(router: $0, delegate: TodayDelegate(opensOn: { $0 == .workout })).any() }),
            ("STARTSCREEN_TODAY_WEIGH_IN", { builder.todayView(router: $0, delegate: TodayDelegate(opensOn: { $0 == .weighIn })).any() }),
            ("STARTSCREEN_TODAY_STEPS", { builder.todayView(router: $0, delegate: TodayDelegate(opensOn: { $0 == .steps })).any() }),
            ("STARTSCREEN_TODAY_MEAL", { builder.todayView(router: $0, delegate: TodayDelegate(opensOn: { if case .meal = $0 { true } else { false } })).any() }),
            ("STARTSCREEN_TODAY_FOOD", { builder.todayView(router: $0, delegate: TodayDelegate(opensOn: { if case .nextMeal = $0 { true } else { false } })).any() }),
            ("STARTSCREEN_TODAY_BACK", { router in
                StageScreen {
                    builder.todaysWorkoutStage(router: router, delegate: TodaysWorkoutCardDelegate(onNotToday: { }))
                } under: {
                    ComebackPlate(comeback: .mock, bestStreak: 9)
                }.any()
            }),
            ("STARTSCREEN_SOCIAL", { builder.socialView(router: $0, delegate: SocialDelegate()).any() }),
            ("STARTSCREEN_TRAINING", { builder.trainingView(delegate: TrainingDelegate(), router: $0).any() }),
            ("STARTSCREEN_WORKOUT_TRACKER", { router in
                ActiveSessionScreen(interactor: interactor) { try? builder.workoutTrackerView(router: router) }.any()
            }),
            ("STARTSCREEN_TEMPLATE_DETAIL", {
                builder.workoutTemplateDetailView(
                    router: $0,
                    delegate: WorkoutTemplateDetailDelegate(workoutTemplate: .mock, mesocycleId: nil, onStartWorkoutPressed: nil)
                ).any()
            }),
            ("STARTSCREEN_PROGRAM_LIBRARY", { builder.mesocycleLibraryView(router: $0).any() }),
            // Onboarding's program chooser, which only shows with onboarding's completion handler.
            ("STARTSCREEN_CHOOSE_PROGRAM", { builder.createMesocycleView(router: $0, delegate: CreateMesocycleDelegate(onComplete: { })).any() }),
            ("STARTSCREEN_PLAN_ROUNDS", { router in
                let editor = PlanEditor(interactor: interactor, plan: .mock, isNew: false)
                let day = editor.plan.workoutTemplates.first { !$0.exercises.isEmpty }
                let slot = day?.exercises.first
                let delegate = PlanExerciseDelegate(editor: editor, dayId: day?.id ?? "", slotId: slot?.id ?? "")
                let presenter = PlanRoundsPresenter(interactor: interactor, router: CoreRouter(router: router, builder: builder), delegate: delegate)
                presenter.onAddAsYouGoPressed()
                return PlanRoundsView(presenter: presenter).any()
            }),
            ("STARTSCREEN_PLAN_NAME", {
                let editor = PlanEditor(interactor: interactor, plan: .mock, isNew: true)
                return builder.planNameView(router: $0, delegate: PlanNameDelegate(editor: editor) { }).any()
            }),
            ("STARTSCREEN_READY_MADE_PLAN", {
                let delegate = PrebuiltMesocycleDetailDelegate(mesocycle: PrebuiltSeedData.mesocycles.first ?? .mock)
                return builder.prebuiltMesocycleDetailView(router: $0, delegate: delegate).any()
            }),
            ("STARTSCREEN_READY_MADE_PLANS", { builder.planPickView(router: $0, delegate: PlanPickDelegate(kind: .readyMade)).any() }),
            ("STARTSCREEN_MACROCYCLE_DETAIL", {
                builder.macrocycleDetailView(router: $0, delegate: MacrocycleDetailDelegate(macrocycle: .mock)).any()
            }),
            ("STARTSCREEN_WORKOUTS", { builder.workoutsView(router: $0, delegate: WorkoutsDelegate()).any() }),
            // Two muscles already picked, so both badges are in the shot.
            ("STARTSCREEN_MUSCLE_PICKER", { router in
                let presenter = CreateExercisePresenter(interactor: interactor, router: CoreRouter(router: router, builder: builder))
                presenter.draft.name = "Dip"
                presenter.draft.tap(.triceps)
                presenter.draft.tap(.upperTraps)
                presenter.draft.tap(.upperTraps)
                return CreateExerciseView(presenter: presenter).any()
            }),
            ("STARTSCREEN_EDIT_WORKOUT", {
                builder.createWorkoutView(router: $0, delegate: CreateWorkoutDelegate(workoutTemplate: .mock)).any()
            }),
            ("STARTSCREEN_ADD_EXERCISES", {
                builder.exercisesPickerView(router: $0, delegate: ExercisesPickerDelegate(addedExercises: .constant([]))).any()
            }),
            ("STARTSCREEN_EXERCISE_NOTES", { builder.workoutNotesView(router: $0, delegate: .sample).any() }),
            ("STARTSCREEN_PLATE_CALCULATOR", { builder.plateCalculatorView(router: $0, delegate: .sample).any() }),
            ("STARTSCREEN_SWAP_EXERCISE", {
                let bench = interactor.allExercises.first { $0.name.contains("Bench Press") }
                return builder.swapExercisePickerView(router: $0, delegate: SwapExerciseDelegate(replacingId: bench?.id), onSelect: { _ in }).any()
            }),
            ("STARTSCREEN_ACTIVE_PROGRAM", { router in
                builder.activeMesocycleView(router: router, delegate: ActiveMesocycleDelegate(mesocycle: .mock)).any()
            }),
            ("STARTSCREEN_EXERCISE_DETAIL", {
                builder.exerciseModelDetailView(router: $0, delegate: ExerciseModelDetailDelegate(exerciseModel: .mock)).any()
            }),
            ("STARTSCREEN_EXERCISE_BLANK", {
                builder.exerciseModelDetailView(router: $0, delegate: ExerciseModelDetailDelegate(exerciseModel: ExerciseModel.userMocks[2])).any()
            }),
            ("STARTSCREEN_EXERCISE_GAPS", { builder.exerciseGapsView(router: $0).any() }),
            ("STARTSCREEN_EXERCISE_EDIT", {
                builder.editExerciseView(router: $0, delegate: EditExerciseDelegate(exercise: ExerciseModel.userMocks[2])).any()
            }),
            ("STARTSCREEN_EQUIPMENT_PICKER", {
                builder.equipmentPickerView(router: $0, delegate: EquipmentPickerDelegate(items: interactor.allEquipmentTypes, chosenItem: .constant([]))).any()
            }),
            ("STARTSCREEN_EXERCISES", { builder.exercisesView(router: $0).any() }),
            ("STARTSCREEN_WORKOUT_HISTORY", { builder.workoutHistoryView(router: $0).any() }),
            ("STARTSCREEN_SESSION_DETAIL", {
                builder.workoutSessionDetailView(router: $0, delegate: WorkoutSessionDetailDelegate(workoutSession: Self.sessionDetailMock)).any()
            }),
            ("STARTSCREEN_GYM_PROFILES", { builder.gymProfilesView(router: $0).any() }),
            ("STARTSCREEN_GYM_RACK", { builder.gymRackView(router: $0, delegate: GymProfileDelegate(gymProfile: Self.rackGym)).any() }),
            ("STARTSCREEN_RACK_ADD", { builder.rackAddView(router: $0, delegate: RackAddDelegate(host: rackHost($0), kind: .plate)).any() }),
            ("STARTSCREEN_RACK_ADD_DUMBBELLS", { router in
                let coreRouter = CoreRouter(router: router, builder: builder)
                let delegate = RackAddDelegate(host: rackHost(router), kind: .dumbbell)
                let presenter = RackAddPresenter(interactor: interactor, router: coreRouter, delegate: delegate)
                presenter.onManyPicked(true)
                for weight in [27.5, 30, 32.5] { presenter.onRackWeightPressed(weight) }
                return RackAddView(presenter: presenter).any()
            }),
            ("STARTSCREEN_RACK_ITEM", { router in
                let host = rackHost(router)
                let item = host.gymProfile.rack(.plate, unit: .kilograms).first
                return item.map { builder.rackItemView(router: router, delegate: RackItemDelegate(host: host, item: $0)).any() } ?? EmptyView().any()
            }),
            ("STARTSCREEN_RACK_MACHINES", {
                builder.rackMachinesView(router: $0, delegate: RackMachinesDelegate(host: rackHost($0)) { _, _ in }).any()
            }),
            ("STARTSCREEN_WEIGHT_STACK", { router in
                let machine = CableMachine.catalogue.first { !$0.ranges.isEmpty }
                var stack = machine?.ranges.first ?? WeightStack(id: "1", name: "Stack", minWeight: 5, maxWeight: 75, increment: 5, unit: .kilograms, isActive: true)
                stack.setSlabCount(12)
                return builder.editWeightRangeView(
                    router: router,
                    delegate: EditWeightRangeDelegate(equipmentName: machine?.name ?? "", range: .constant(stack), machine: machine?.equipmentRef)
                ).any()
            }),
            ("STARTSCREEN_NUTRITION", { builder.nutritionView(delegate: NutritionDelegate(), router: $0).any() }),
            ("STARTSCREEN_ADD_MEAL", {
                builder.addMealView(router: $0, delegate: AddMealDelegate(mealLog: Self.newDinner)).any()
            }),
            ("STARTSCREEN_ADD_MEAL_SEARCH", {
                builder.addMealView(router: $0, delegate: AddMealDelegate(mealLog: Self.newDinner, opensOn: .search)).any()
            }),
            ("STARTSCREEN_MEAL_DETAIL", { builder.mealDetailView(router: $0, delegate: MealDetailDelegate(meal: .mock)).any() }),
            ("STARTSCREEN_RECIPES", { builder.recipesView(router: $0).any() }),
            ("STARTSCREEN_RECIPE_DETAIL", {
                builder.recipeDetailView(router: $0, delegate: RecipeDetailDelegate(recipeTemplate: .mock)).any()
            }),
            ("STARTSCREEN_FOODS", { builder.foodsView(router: $0).any() }),
            ("STARTSCREEN_FOOD_AMOUNT", { builder.foodAmountView(router: $0, delegate: FoodAmountDelegate(pick: .food(.mockChickenBreast))).any() }),
            ("STARTSCREEN_CREATE_FOOD", { builder.createFoodView(router: $0, delegate: CreateFoodDelegate()).any() }),
            ("STARTSCREEN_CREATE_FOOD_LABEL", {
                builder.createFoodView(router: $0, delegate: CreateFoodDelegate(label: .mockGreekYogurt)).any()
            }),
            ("STARTSCREEN_EDIT_FOOD", {
                builder.createFoodView(router: $0, delegate: CreateFoodDelegate(editing: .mockGreekYogurt)).any()
            }),
            ("STARTSCREEN_EDIT_RECIPE", { builder.createRecipeView(router: $0, delegate: CreateRecipeDelegate(editing: .mock)).any() }),
            ("STARTSCREEN_CREATE_RECIPE", { builder.createRecipeView(router: $0, delegate: CreateRecipeDelegate(name: "Chicken Chili")).any() }),
            // One item already on the plate, so the "N on plate" toolbar text and a quick-add
            // checkmark have something to show.
            ("STARTSCREEN_NUTRITION_LIBRARY_PICKER", { router in
                builder.nutritionLibraryPickerView(
                    router: router,
                    delegate: NutritionLibraryPickerDelegate(opensOn: .library, plate: { [.mock] }, onPick: { _ in })
                ).any()
            }),
            ("STARTSCREEN_ANALYTICS", { builder.analyticsView(delegate: AnalyticsDelegate(), router: $0).any() }),
            ("STARTSCREEN_EVERYTHING_YOU_TRACK", { builder.progressLibraryView(router: $0).any() }),
            ("STARTSCREEN_BODY_METRICS", { builder.bodyMetricsView(router: $0, delegate: BodyMetricsDelegate()).any() }),
            ("STARTSCREEN_SCALE_WEIGHT", { builder.scaleWeightView(router: $0, delegate: ScaleWeightDelegate()).any() }),
            ("STARTSCREEN_MEASURE", { builder.measureView(router: $0, delegate: MeasureDelegate()).any() }),
            ("STARTSCREEN_MUSCLE_GROUPS", { builder.muscleGroupsView(router: $0, delegate: MuscleGroupsDelegate()).any() }),
            ("STARTSCREEN_HABITS", { builder.habitsView(router: $0, delegate: HabitsDelegate()).any() }),
            ("STARTSCREEN_MEASUREMENT_DETAIL", { builder.bodyMeasurementDetailView(router: $0, kind: .waist).any() }),
            ("STARTSCREEN_LOG_WEIGHT", { builder.logWeightView(router: $0).any() }),
            ("STARTSCREEN_LOG_MEASUREMENT", { builder.logMeasurementView(router: $0, kind: .waist).any() }),
            ("STARTSCREEN_NUTRITION_ANALYTICS", {
                builder.nutritionAnalyticsView(router: $0, delegate: NutritionAnalyticsDelegate()).any()
            }),
            ("STARTSCREEN_CALORIES", {
                builder.nutritionMetricDetailView(router: $0, metric: .calories, delegate: NutritionMetricDetailDelegate()).any()
            }),
            ("STARTSCREEN_STEPS", { builder.stepsView(router: $0, delegate: StepsDelegate()).any() }),
            ("STARTSCREEN_PHOTOS_COMPARED", { _ in
                let photos = ProgressPhotoModel.mocks
                let figures = ProgressFigures(weightUnit: .kilograms, lengthUnit: .centimeters, loadUnit: { _ in .kilograms })
                let pair = PhotoPair(before: photos[0], after: photos[1], figures: figures)
                return ProgressPhotoCompareView(delegate: ProgressPhotoCompareDelegate(pair: pair, onShare: { })).any()
            }),
            ("STARTSCREEN_COACH", { builder.coachView(router: $0, delegate: CoachDelegate()).any() }),
            ("STARTSCREEN_COACH_CHAT", { builder.coachView(router: $0, delegate: CoachDelegate(chatId: CoachChat.mocks[0].id)).any() }),
            ("STARTSCREEN_COACH_CHATS", { builder.coachChatsView(router: $0, delegate: CoachChatsDelegate()).any() }),
            ("STARTSCREEN_COACH_SETTINGS", { builder.coachSettingsView(router: $0).any() }),
            ("STARTSCREEN_COACH_CONSENT", { _ in CoachConsentView(isSaving: false, onAllow: { }, onDecline: { }).any() }),
            ("STARTSCREEN_FOOD_UNITS", { builder.foodUnitsView(router: $0).any() }),
            ("STARTSCREEN_SETTINGS", { builder.settingsView(router: $0).any() }),
            ("STARTSCREEN_EDIT_PROFILE", { builder.editProfileView(router: $0, delegate: EditProfileDelegate()).any() }),
            ("STARTSCREEN_DELETE_ACCOUNT", { builder.deleteAccountView(router: $0).any() }),
            ("STARTSCREEN_SIRI", { builder.siriView(router: $0, delegate: SiriDelegate()).any() }),
            ("STARTSCREEN_WHY_SUBSCRIBE", { builder.subscriptionView(router: $0).any() }),
            ("STARTSCREEN_PAYWALL", { builder.paywallView(router: $0, isOnboarding: true).any() }),
            ("STARTSCREEN_FOLLOWERS", {
                builder.followersListView(router: $0, delegate: FollowersListDelegate(followers: UserModel.mocks)).any()
            }),
            // MARK: - Invites
            // Social receiving the mock invite link, as a tapped `compound://join/` would.
            ("STARTSCREEN_INVITE", { router in
                builder.socialView(router: router, delegate: SocialDelegate())
                    .task {
                        try? await Task.sleep(for: .seconds(1))
                        DeepLink.join(code: MockInviteService.sampleCode).post()
                    }
                    .any()
            }),
            // MARK: - Tab bar accessory
            // Without the draft meal an earlier run may have left on the device.
            ("STARTSCREEN_TAB_BAR", { tabBar($0).task { try? interactor.deleteDraftMeal() }.any() }),
            ("STARTSCREEN_TAB_TRAINING", { tabBar($0, opensOn: .training).any() }),
            ("STARTSCREEN_TAB_NUTRITION", { tabBar($0, opensOn: .nutrition).any() }),
            ("STARTSCREEN_TAB_PROGRESS", { tabBar($0, opensOn: .progress).any() }),
            ("STARTSCREEN_TAB_SOCIAL", { tabBar($0, opensOn: .social).any() }),
            // A draft meal that comes after five seconds and goes five seconds later, over and over, to
            // see the foot card make room for it.
            ("STARTSCREEN_TAB_ACCESSORY_COMES_AND_GOES", { router in
                tabBar(router)
                    .task {
                        while (try? await Task.sleep(for: .seconds(5))) != nil {
                            if interactor.draftMeal == nil { try? interactor.updateDraftMeal(.mock) } else { try? interactor.deleteDraftMeal() }
                        }
                    }
                    .any()
            }),
            // The whole tab bar, so the accessory above it is in the shot: a workout, a workout
            // resting, and a draft meal.
            ("STARTSCREEN_TAB_ACCESSORY_WORKOUT", { router in
                ActiveSessionScreen(interactor: interactor) { tabBar(router) }.any()
            }),
            ("STARTSCREEN_TAB_ACCESSORY_REST", { router in
                ActiveSessionScreen(interactor: interactor) { tabBar(router) }
                    .task {
                        try? await Task.sleep(for: .seconds(1))
                        guard let session = interactor.activeSession else { return }
#if !targetEnvironment(macCatalyst)
                        interactor.startRest(durationSeconds: 90, session: session, currentExerciseIndex: 0)
                        #endif
                    }
                    .any()
            }),
            ("STARTSCREEN_TAB_ACCESSORY_MEAL", { router in
                tabBar(router)
                    .task { try? interactor.updateDraftMeal(.mock) }
                    .any()
            }),
            // MARK: - Plates
            // The plates style's shared parts, a page each.
            ("STARTSCREEN_PLATES_CARDS", { _ in Self.plates("cards") }),
            ("STARTSCREEN_PLATES_CHOICES", { _ in Self.plates("choices") }),
            ("STARTSCREEN_PLATES_FIGURES", { _ in Self.plates("figures") }),
            ("STARTSCREEN_PLATES_CHARTS", { _ in Self.plates("charts") }),
            ("STARTSCREEN_PLATES_RULER", { _ in Self.plates("ruler") }),
            ("STARTSCREEN_PLATES_KEYPAD", { _ in Self.plates("keypad") }),
            ("STARTSCREEN_PLATES_STATES", { _ in Self.plates("states") }),
            // MARK: - WeeklyReview
            ("STARTSCREEN_YOUR_WEEKS", { builder.yourWeeksView(router: $0).any() }),
            ("STARTSCREEN_WEEK_STORY", {
                builder.weekStoryView(router: $0, delegate: WeekStoryDelegate(week: .checkIn(weekStart: .now))).any()
            }),
            // MARK: - Muscle Balance
            ("STARTSCREEN_MUSCLE_BALANCE", { builder.muscleBalanceView(router: $0).any() })
        ]
    }
}

extension AppViewForUITesting {

    /// A gym with something on every shelf.
    private static var rackGym: GymProfileModel {
        var gym = GymProfileModel.mock
        for weight in [10.0, 12.5, 15, 20, 25] { gym.putOnRack(RackDraft(kind: .dumbbell, weight: weight, unit: .kilograms)) }
        gym.putOnRack(RackDraft(kind: .band, weight: 20, unit: .kilograms, name: "Green Band", colour: Color.green.asHex()))
        return gym
    }

    private func rackHost(_ router: AnyRouter) -> GymProfilePresenter {
        GymProfilePresenter(interactor: interactor, router: CoreRouter(router: router, builder: builder), gymProfile: Self.rackGym)
    }
}

/// Starts a workout from the mock template before showing the tracker, which cannot be built
/// without an active session. The mock scenario keeps the session in memory, so it does not
/// leak into the next launch.
private struct ActiveSessionScreen<Content: View>: View {
    let interactor: CoreInteractor
    @ViewBuilder let content: () -> Content
    @State private var isReady = false

    var body: some View {
        if isReady {
            content()
        } else {
            ProgressView()
                .task {
                    try? await interactor.startWorkout(for: .mock, in: nil)
                    isReady = true
                }
        }
    }
}

// MARK: - Challenges

extension AppViewForUITesting {

    /// `STARTSCREEN_CHALLENGES` opens the create screen, `STARTSCREEN_CHALLENGE_DETAIL` the first
    /// seeded mock challenge's standings.
    private var challengesScreen: ((AnyRouter) -> AnyView)? {
        let arguments = ProcessInfo.processInfo.arguments
        let builder = builder
        if arguments.contains("STARTSCREEN_CHALLENGE_DETAIL") {
            return { builder.challengeDetailView(router: $0, delegate: ChallengeDetailDelegate(challenge: .mock)).any() }
        }
        if arguments.contains("STARTSCREEN_CHALLENGES") {
            return { builder.createChallengeView(router: $0).any() }
        }
        return nil
    }
}

// MARK: - ProgressPhotos

extension AppViewForUITesting {

    /// `STARTSCREEN_PROGRESS_PHOTOS` opens the grid on the two mock photos, whose images are
    /// asset-catalogue names.
    private var progressPhotosScreen: ((AnyRouter) -> AnyView)? {
        guard ProcessInfo.processInfo.arguments.contains("STARTSCREEN_PROGRESS_PHOTOS") else { return nil }
        let builder = builder
        return { builder.progressPhotosView(router: $0).any() }
    }
}

// MARK: - The active workout

extension AppViewForUITesting {

    /// `STARTSCREEN_TRACKER_*` opens the active workout at one of its moments.
    private var trackerMomentScreen: ((AnyRouter) -> AnyView)? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let moment = TrackerMoment.allCases.first(where: { arguments.contains($0.rawValue) }) else { return nil }
        let builder = builder
        return { TrackerMomentScreen(builder: builder, router: $0, moment: moment).any() }
    }

    /// The food screens at one of theirs.
    private var foodMomentScreen: ((AnyRouter) -> AnyView)? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let moment = FoodMoment.allCases.first(where: { arguments.contains($0.rawValue) }) else { return nil }
        let builder = builder
        return { FoodMomentScreen(builder: builder, router: $0, moment: moment).any() }
    }

    /// Progress for one person at one moment.
    private var progressMomentScreen: ((AnyRouter) -> AnyView)? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let moment = ProgressMoment.allCases.first(where: { arguments.contains($0.rawValue) }) else { return nil }
        let builder = builder
        return { ProgressMomentScreen(builder: builder, router: $0, moment: moment).any() }
    }

    /// The plan editor at one moment.
    private var planMomentScreen: ((AnyRouter) -> AnyView)? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let moment = PlanMoment.allCases.first(where: { arguments.contains($0.rawValue) }) else { return nil }
        let builder = builder
        return { PlanMomentScreen(builder: builder, router: $0, moment: moment).any() }
    }

    /// A finished workout being put right.
    private var finishedMomentScreen: ((AnyRouter) -> AnyView)? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let moment = FinishedMoment.allCases.first(where: { arguments.contains($0.rawValue) }) else { return nil }
        let builder = builder
        return { FinishedMomentScreen(builder: builder, router: $0, moment: moment).any() }
    }

    /// Your Plan for one person at one moment.
    private var yourPlanMomentScreen: ((AnyRouter) -> AnyView)? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let moment = YourPlanMoment.allCases.first(where: { arguments.contains($0.rawValue) }) else { return nil }
        let builder = builder
        return { YourPlanMomentScreen(builder: builder, router: $0, moment: moment).any() }
    }

    /// Programs and their blocks.
    private var programMomentScreen: ((AnyRouter) -> AnyView)? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let moment = ProgramMoment.allCases.first(where: { arguments.contains($0.rawValue) }) else { return nil }
        let builder = builder
        return { ProgramMomentScreen(builder: builder, router: $0, moment: moment).any() }
    }

    /// A block or a plan that is done.
    private var blockMomentScreen: ((AnyRouter) -> AnyView)? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let moment = BlockMoment.allCases.first(where: { arguments.contains($0.rawValue) }) else { return nil }
        let builder = builder
        return { BlockMomentScreen(builder: builder, router: $0, moment: moment).any() }
    }

    /// The Training tab.
    private var trainingMomentScreen: ((AnyRouter) -> AnyView)? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let moment = TrainingMoment.allCases.first(where: { arguments.contains($0.rawValue) }) else { return nil }
        let builder = builder
        return { TrainingMomentScreen(builder: builder, router: $0, moment: moment).any() }
    }

    /// The workouts beside their usual.
    private var loadMomentScreen: ((AnyRouter) -> AnyView)? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let moment = LoadMoment.allCases.first(where: { arguments.contains($0.rawValue) }) else { return nil }
        let builder = builder
        return { LoadMomentScreen(builder: builder, router: $0, moment: moment).any() }
    }

    /// The energy balance.
    private var balanceMomentScreen: ((AnyRouter) -> AnyView)? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let moment = BalanceMoment.allCases.first(where: { arguments.contains($0.rawValue) }) else { return nil }
        let builder = builder
        return { BalanceMomentScreen(builder: builder, router: $0, moment: moment).any() }
    }

    /// Social with friends made up for it.
    private var socialMomentScreen: ((AnyRouter) -> AnyView)? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let moment = SocialMoment.allCases.first(where: { arguments.contains($0.rawValue) }) else { return nil }
        let builder = builder
        return { SocialMomentScreen(builder: builder, router: $0, moment: moment).any() }
    }

    /// A profile at one moment, with a made-up person.
    private var profileMomentScreen: ((AnyRouter) -> AnyView)? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let moment = ProfileMoment.allCases.first(where: { arguments.contains($0.rawValue) }) else { return nil }
        let builder = builder
        return { ProfileMomentScreen(builder: builder, router: $0, moment: moment).any() }
    }

    /// The first days, for somebody with nothing in the app yet.
    private var firstRunMomentScreen: ((AnyRouter) -> AnyView)? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let moment = FirstRunMoment.allCases.first(where: { arguments.contains($0.rawValue) }) else { return nil }
        let builder = builder
        return { FirstRunMomentScreen(builder: builder, router: $0, moment: moment).any() }
    }

    /// Settings, with what somebody changed.
    private var settingsMomentScreen: ((AnyRouter) -> AnyView)? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let moment = SettingsMoment.allCases.first(where: { arguments.contains($0.rawValue) }) else { return nil }
        let builder = builder
        return { SettingsMomentScreen(builder: builder, router: $0, moment: moment).any() }
    }

    /// Runs and rides, with an Apple Health made up for it.
    private var runsMomentScreen: ((AnyRouter) -> AnyView)? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let moment = RunsMoment.allCases.first(where: { arguments.contains($0.rawValue) }) else { return nil }
        let builder = builder
        return { RunsMomentScreen(builder: builder, router: $0, moment: moment).any() }
    }

    /// `STARTSCREEN_HABIT_*` opens one moment of the training habit loop.
    private var habitMomentScreen: ((AnyRouter) -> AnyView)? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let moment = HabitMoment.allCases.first(where: { arguments.contains($0.rawValue) }) else { return nil }
        let builder = builder
        return { HabitMomentScreen(builder: builder, router: $0, moment: moment).any() }
    }

    /// `STARTSCREEN_MOVED_*` opens a smaller page, sheet or empty state.
    private var movedMomentScreen: ((AnyRouter) -> AnyView)? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let moment = MovedMoment.allCases.first(where: { arguments.contains($0.rawValue) }) else { return nil }
        let builder = builder
        return { MovedMomentScreen(builder: builder, router: $0, moment: moment).any() }
    }

    /// `STARTSCREEN_SHEET_*` opens a sheet that another screen holds.
    private var sheetMomentScreen: ((AnyRouter) -> AnyView)? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let moment = SheetMoment.allCases.first(where: { arguments.contains($0.rawValue) }) else { return nil }
        let builder = builder
        return { SheetMomentScreen(builder: builder, router: $0, moment: moment).any() }
    }

    /// Today after enough was logged to stack.
    private var todayMomentScreen: ((AnyRouter) -> AnyView)? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let moment = TodayScreenMoment.allCases.first(where: { arguments.contains($0.rawValue) }) else { return nil }
        let builder = builder
        return { TodayMomentScreen(builder: builder, router: $0, moment: moment).any() }
    }

    /// `STARTSCREEN_RACEPLAN_*` opens one moment of the training plan.
    private var racePlanMomentScreen: ((AnyRouter) -> AnyView)? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let moment = RacePlanMoment.allCases.first(where: { arguments.contains($0.rawValue) }) else { return nil }
        return { RacePlanMomentScreen(router: $0, moment: moment).any() }
    }

    /// `STARTSCREEN_WHATS_NEW_*` and `STARTSCREEN_TIP_*`: the news of a version, and the tips.
    private var whatsNewMomentScreen: ((AnyRouter) -> AnyView)? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let moment = WhatsNewMoment.allCases.first(where: { arguments.contains($0.rawValue) }) else { return nil }
        let builder = builder
        return { WhatsNewMomentScreen(builder: builder, router: $0, moment: moment).any() }
    }

    /// In steps, which the compiler reads quicker than one long chain.
    private var momentScreen: ((AnyRouter) -> AnyView)? {
        if let screen = trackerMomentScreen ?? foodMomentScreen ?? progressMomentScreen { return screen }
        if let screen = planMomentScreen ?? finishedMomentScreen ?? yourPlanMomentScreen { return screen }
        if let screen = firstRunMomentScreen ?? sheetMomentScreen ?? todayMomentScreen { return screen }
        if let screen = settingsMomentScreen ?? runsMomentScreen ?? movedMomentScreen ?? habitMomentScreen { return screen }
        if let screen = programMomentScreen ?? blockMomentScreen ?? racePlanMomentScreen ?? whatsNewMomentScreen { return screen }
        if let screen = profileMomentScreen { return screen }
        return trainingMomentScreen ?? balanceMomentScreen ?? loadMomentScreen ?? socialMomentScreen
    }
}
