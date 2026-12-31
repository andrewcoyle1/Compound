//
//  MovedMomentScreen.swift
//  Compound
//
//  The smaller pages, sheets and empty states that no other start screen opens, for screenshots and
//  previews, on data made up here. Nothing is saved.
//

import SwiftUI

/// Named by the launch argument that opens it, which `scripts/screenshots.sh` finds here.
enum MovedMoment: String, CaseIterable {
    // Progress and food
    case library = "STARTSCREEN_MOVED_LIBRARY"
    case everyEntry = "STARTSCREEN_MOVED_EVERY_ENTRY"
    case exerciseAnalytics = "STARTSCREEN_MOVED_EXERCISE_ANALYTICS"
    case ratio = "STARTSCREEN_MOVED_RATIO"
    case nutritionOverview = "STARTSCREEN_MOVED_NUTRITION_OVERVIEW"
    case method = "STARTSCREEN_MOVED_METHOD"
    case dayActions = "STARTSCREEN_MOVED_DAY_ACTIONS"
    case calendar = "STARTSCREEN_MOVED_CALENDAR"
    case nutrients = "STARTSCREEN_MOVED_NUTRIENTS"
    case moreNutrients = "STARTSCREEN_MOVED_MORE_NUTRIENTS"
    case mealTime = "STARTSCREEN_MOVED_MEAL_TIME"
    // Training
    case search = "STARTSCREEN_MOVED_SEARCH"
    case searchNothing = "STARTSCREEN_MOVED_SEARCH_NOTHING"
    case editFinished = "STARTSCREEN_MOVED_EDIT_FINISHED"
    case setRest = "STARTSCREEN_MOVED_SET_REST"
    case startTime = "STARTSCREEN_MOVED_START_TIME"
    case exerciseSettings = "STARTSCREEN_MOVED_EXERCISE_SETTINGS"
    case variation = "STARTSCREEN_MOVED_VARIATION"
    case setTarget = "STARTSCREEN_MOVED_SET_TARGET"
    case setPlan = "STARTSCREEN_MOVED_SET_PLAN"
    case weeklyTargets = "STARTSCREEN_MOVED_WEEKLY_TARGETS"
    case equipment = "STARTSCREEN_MOVED_EQUIPMENT"
    case rename = "STARTSCREEN_MOVED_RENAME"
    case importPicker = "STARTSCREEN_MOVED_IMPORT_PICKER"
    // The gym
    case gym = "STARTSCREEN_MOVED_GYM"
    case newGym = "STARTSCREEN_MOVED_NEW_GYM"
    case band = "STARTSCREEN_MOVED_BAND"
    case addBand = "STARTSCREEN_MOVED_ADD_BAND"
    case bodyWeight = "STARTSCREEN_MOVED_BODY_WEIGHT"
    case fixedBar = "STARTSCREEN_MOVED_FIXED_BAR"
    case freeWeight = "STARTSCREEN_MOVED_FREE_WEIGHT"
    case loadableBar = "STARTSCREEN_MOVED_LOADABLE_BAR"
    case accessory = "STARTSCREEN_MOVED_ACCESSORY"
    case machine = "STARTSCREEN_MOVED_MACHINE"
    case addStack = "STARTSCREEN_MOVED_ADD_STACK"
    case addMachine = "STARTSCREEN_MOVED_ADD_MACHINE"
    // People and settings
    case followers = "STARTSCREEN_MOVED_FOLLOWERS"
    case weeklyGoal = "STARTSCREEN_MOVED_WEEKLY_GOAL"
    case about = "STARTSCREEN_MOVED_ABOUT"
    case licences = "STARTSCREEN_MOVED_LICENCES"
    case legal = "STARTSCREEN_MOVED_LEGAL"
    case banner = "STARTSCREEN_MOVED_BANNER"
    case foodTiles = "STARTSCREEN_MOVED_FOOD_TILES"
    case timelineTiles = "STARTSCREEN_MOVED_TIMELINE_TILES"
    case messages = "STARTSCREEN_MOVED_MESSAGES"

    /// Shown over a page, as the app shows it.
    var isSheet: Bool {
        switch self {
        case .method, .dayActions, .calendar, .nutrients, .moreNutrients, .mealTime, .setRest, .startTime: true
        case .exerciseSettings, .variation, .setTarget, .setPlan, .weeklyTargets, .equipment, .rename, .importPicker: true
        case .newGym, .addBand, .addStack, .addMachine, .weeklyGoal: true
        default: false
        }
    }
}

private extension MovedMoment {
    /// As tall as the app opens it.
    var size: ResizableSheetConfig? {
        switch self {
        case .dayActions: .compact
        case .setRest, .variation, .setPlan, .rename, .weeklyGoal: .half
        default: nil
        }
    }
}

struct MovedMomentScreen: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: MovedMoment

    var body: some View {
        if moment.isSheet {
            Color.canvas.ignoresSafeArea().task { await open() }
        } else {
            MovedPage(builder: builder, router: router, moment: moment)
        }
    }

    /// After the cover this stands in has arrived.
    private func open() async {
        try? await Task.sleep(for: .milliseconds(700))
        let builder = builder
        let moment = moment
        router.showScreen(moment.size.map { .sheetConfig(config: $0) } ?? .sheet) { router in
            MovedSheet(builder: builder, router: router, moment: moment)
        }
    }
}

// MARK: - Pages

private struct MovedPage: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: MovedMoment

    var body: some View {
        switch moment {
        case .library: builder.progressLibraryView(router: router)
        case .everyEntry: MovedEntries(builder: builder, router: router)
        case .exerciseAnalytics: builder.exerciseAnalyticsView(router: router, delegate: ExerciseAnalyticsDelegate())
        case .ratio: builder.bodyRatioView(router: router, delegate: BodyRatioDelegate(kind: .waistToHeight))
        case .nutritionOverview: builder.nutritionOverviewView(router: router, delegate: NutritionOverviewDelegate())
        case .search: MovedSearch(builder: builder, router: router, words: "press")
        case .searchNothing: MovedSearch(builder: builder, router: router, words: "zzz")
        case .editFinished: MovedEditor(builder: builder, router: router)
        case .followers: builder.followersListView(router: router, delegate: FollowersListDelegate(followers: UserModel.mocks, canRemoveFollowers: true))
        case .about: builder.aboutView(router: router, delegate: AboutDelegate())
        case .licences: builder.licencesView(router: router, delegate: LicencesDelegate())
        case .legal: builder.legalView(router: router, delegate: LegalDelegate())
        default: settings
        }
    }

    @ViewBuilder private var settings: some View {
        switch moment {
        case .banner: builder.loggerBannerView(router: router, delegate: LoggerBannerDelegate())
        case .foodTiles: builder.loggerFoodTilesView(router: router, delegate: LoggerFoodTilesDelegate())
        case .timelineTiles: builder.timelineFoodTilesView(router: router, delegate: TimelineFoodTilesDelegate())
        case .messages: messages
        default: kit
        }
    }

    @ViewBuilder private var kit: some View {
        switch moment {
        case .band: builder.editBandView(router: router, band: .constant(.mock))
        case .bodyWeight: builder.editBodyWeightView(router: router, bodyWeight: .constant(.mock))
        case .fixedBar: builder.editFixedWeightBarView(router: router, fixedWeightBar: .constant(.mock))
        case .freeWeight: builder.editFreeWeightView(router: router, freeWeight: .constant(.mock))
        case .loadableBar: builder.editLoadableBarView(router: router, loadableBar: .constant(.mock))
        case .accessory: builder.editLoadableAccessoryView(router: router, loadableAccessory: .constant(.mock))
        case .machine: builder.editStackMachineView(router: router, machine: .constant(PinLoadedMachine.mock))
        default: builder.gymProfileView(router: router, delegate: GymProfileDelegate(gymProfile: .mock))
        }
    }

    private var messages: some View {
        VStack(spacing: PlateMetrics.gap) {
            AppToastView(toast: AppToast(style: .progress, message: String(localized: "Couldn't save your workout. Retrying…")))
            AppToastView(toast: AppToast(style: .success, message: String(localized: "Workout saved.")))
            ActivityNotificationBannerView(notification: ActivityNotificationModel(
                id: "moved", type: .like, actorId: "a", actorName: "Jane Smith", actorImageUrl: nil, sessionId: "s",
                sessionAuthorId: "u", commentText: nil, dateCreated: Date(), isRead: false
            ))
            Spacer()
        }
        .padding(Spacing.l)
        .background(Color.canvas)
    }
}

/// Every waist measurement, once they are read.
private struct MovedEntries: View {
    let builder: CoreBuilder
    let router: AnyRouter

    @State private var presenter: BodyMeasurementDetailPresenter?

    var body: some View {
        if let presenter {
            MetricAllDataView(presenter: presenter)
        } else {
            ProgressView().task {
                let waist = BodyMeasurementDetailPresenter(
                    kind: .waist, interactor: builder.interactor, router: CoreRouter(router: router, builder: builder)
                )
                await waist.onAppear()
                presenter = waist
            }
        }
    }
}

/// The Training tab with something typed in its search.
private struct MovedSearch: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let words: String

    @State private var training: TrainingPresenter?

    var body: some View {
        let coreRouter = CoreRouter(router: router, builder: builder)
        if let training {
            TrainingView(
                presenter: training,
                plan: ActiveMesocyclePresenter(interactor: builder.interactor, router: coreRouter),
                delegate: TrainingDelegate()
            )
        } else {
            Color.canvas.onAppear {
                let presenter = TrainingPresenter(interactor: builder.interactor, router: coreRouter)
                presenter.searchString = words
                training = presenter
            }
        }
    }
}

/// A finished workout with its exercises being edited.
private struct MovedEditor: View {
    let builder: CoreBuilder
    let router: AnyRouter

    @State private var session: WorkoutSessionModel?
    @State private var detail: WorkoutSessionDetailPresenter?

    var body: some View {
        if let session, let detail {
            WorkoutSessionDetailView(
                presenter: detail,
                delegate: WorkoutSessionDetailDelegate(workoutSession: session),
                authorHeader: { builder.authorHeaderView(router: router, delegate: $0) },
                exerciseEditor: { builder.exerciseEditorView(router: router, delegate: $0, isExpanded: $1) }
            )
        } else {
            ProgressView().task { await prepare() }
        }
    }

    /// Only the author edits, so it waits for the mock sign-in.
    private func prepare() async {
        for _ in 0..<40 where builder.interactor.currentUser == nil {
            try? await Task.sleep(for: .milliseconds(50))
        }
        let sample = FinishedMomentScreen.sample(authorId: builder.interactor.currentUser?.userId ?? "", isLeftRunning: false)
        let presenter = WorkoutSessionDetailPresenter(
            interactor: builder.interactor, router: CoreRouter(router: router, builder: builder)
        )
        presenter.enterEditMode(session: sample)
        detail = presenter
        session = sample
    }
}

// MARK: - Sheets

private struct MovedSheet: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: MovedMoment

    var body: some View {
        switch moment {
        case .method: MethodInfoSheet(info: .weightTrend)
        case .dayActions: builder.timelineActionsView(router: router, delegate: TimelineActionsDelegate())
        case .calendar:
            builder.calendarView(router: router, delegate: CalendarDelegate(onDateSelected: { _ in }, markersByDay: {
                NutritionPresenter(interactor: builder.interactor, router: CoreRouter(router: router, builder: builder)).calorieMarkersByDay()
            }))
        case .nutrients: AllNutrientsSheet(title: String(localized: "Lunch"), nutrients: MealLogModel.mock.totalNutrients)
        case .moreNutrients: MoreNutrientsSheet(nutrients: .constant(MealLogModel.mock.totalNutrients), amount: "100 g")
        case .mealTime: MealTimeSheet(date: Date()) { _ in }
        case .setRest: SetRestSheet(minutes: .constant(1), seconds: .constant(30)) { }
        case .startTime: WorkoutSessionStartTimeSheet(date: Date()) { _ in }
        case .weeklyGoal: builder.weeklyGoalView(router: router)
        default: training
        }
    }

    @ViewBuilder private var training: some View {
        switch moment {
        case .exerciseSettings: builder.exerciseSettingsView(router: router, delegate: ExerciseSettingsDelegate(exercise: .mock))
        case .variation:
            builder.workoutExerciseEquipmentSheetView(
                router: router,
                delegate: WorkoutExerciseEquipmentSheetDelegate(exercise: .constant(.mock), onSelect: { _ in })
            )
        case .setTarget: builder.setTargetView(router: router, delegate: SetTargetDelegate(exercise: .constant(.mock)))
        case .setPlan:
            builder.setPlanDetailView(
                router: router,
                delegate: SetPlanDetailDelegate(
                    setTarget: SetTarget(setNumber: 3, minReps: 8, maxReps: 8, setType: .drop, dropCount: 2), onChange: { _ in }
                )
            )
        case .weeklyTargets: builder.weeklyTargetsView(router: router, delegate: WeeklyTargetsDelegate(exercise: .mock, onChange: { _ in }))
        case .equipment:
            builder.equipmentPickerView(
                router: router,
                delegate: EquipmentPickerDelegate(
                    items: GymProfileModel.mock.freeWeights.map(AnyEquipment.init),
                    chosenItem: .constant([FreeWeights.mock.equipmentRef])
                )
            )
        case .rename:
            builder.renameWorkoutTemplateModelView(
                router: router, delegate: RenameWorkoutTemplateModelDelegate(initialName: "Push Day A", onSave: { _ in })
            )
        case .importPicker: builder.importExercisePickerView(router: router, name: "Incline press") { _ in }
        default: gym
        }
    }

    @ViewBuilder private var gym: some View {
        switch moment {
        case .addBand: builder.addBandView(router: router, delegate: AddBandDelegate(band: .constant(.mock), unit: .kilograms))
        case .addStack:
            builder.addWeightStackView(
                router: router,
                delegate: AddWeightStackDelegate(machineName: "Leg Press", stacks: [], unit: .kilograms) { _ in }
            )
        case .addMachine: builder.addGymMachineView(router: router, delegate: AddGymMachineDelegate { _ in })
        default: builder.createGymProfileView(router: router, delegate: CreateGymProfileDelegate())
        }
    }
}

#Preview("Search") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    return RouterView { router in MovedMomentScreen(builder: builder, router: router, moment: .search) }
}

#Preview("Gym") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    return RouterView { router in MovedMomentScreen(builder: builder, router: router, moment: .gym) }
}
