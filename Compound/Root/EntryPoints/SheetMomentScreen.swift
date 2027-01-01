//
//  SheetMomentScreen.swift
//  Compound
//
//  The sheets that open from inside another screen and that no other start screen reaches, for
//  screenshots and previews, on data made up here. Nothing is saved.
//

import SwiftUI

/// Named by the launch argument that opens it, which `scripts/screenshots.sh` finds here.
enum SheetMoment: String, CaseIterable {
    // Over the page that opens them
    case stepGoal = "STARTSCREEN_SHEET_STEP_GOAL"
    case recipeMethod = "STARTSCREEN_SHEET_RECIPE_METHOD"
    case copyDay = "STARTSCREEN_SHEET_COPY_DAY"
    case whyProtein = "STARTSCREEN_SHEET_WHY_PROTEIN"
    case setting = "STARTSCREEN_SHEET_SETTING"
    case expenditureStart = "STARTSCREEN_SHEET_EXPENDITURE_START"
    case timerLength = "STARTSCREEN_SHEET_TIMER_LENGTH"
    case timerExercise = "STARTSCREEN_SHEET_TIMER_EXERCISE"
    case swapAny = "STARTSCREEN_SHEET_SWAP_ANY"
    case importCheck = "STARTSCREEN_SHEET_IMPORT_CHECK"
    case mealSearch = "STARTSCREEN_SHEET_MEAL_SEARCH"
    case feedback = "STARTSCREEN_SHEET_FEEDBACK"
    case feedbackOffer = "STARTSCREEN_SHEET_FEEDBACK_OFFER"
    case feedbackPicture = "STARTSCREEN_SHEET_FEEDBACK_PICTURE"
    // The camera in the foot
    case scanBarcode = "STARTSCREEN_CAMERA_BARCODE"
    case scanAmount = "STARTSCREEN_CAMERA_AMOUNT"
    case scanUnknown = "STARTSCREEN_CAMERA_UNKNOWN"
    case scanNone = "STARTSCREEN_CAMERA_NONE"
    case scanType = "STARTSCREEN_CAMERA_TYPE"
    case scanLabel = "STARTSCREEN_CAMERA_LABEL"
    case mealCamera = "STARTSCREEN_CAMERA_MEAL"
    // On their own
    case reminderHour = "STARTSCREEN_SHEET_REMINDER_HOUR"
    case pair = "STARTSCREEN_SHEET_PAIR"
    case parts = "STARTSCREEN_SHEET_PARTS"
    case deleted = "STARTSCREEN_SHEET_DELETED"
    case duration = "STARTSCREEN_SHEET_DURATION"
    case mealNote = "STARTSCREEN_SHEET_MEAL_NOTE"
    case shareTo = "STARTSCREEN_SHEET_SHARE_TO"
    case report = "STARTSCREEN_SHEET_REPORT"
    case importPlan = "STARTSCREEN_SHEET_IMPORT"
    case assessment = "STARTSCREEN_SHEET_ASSESSMENT"
    case addBodyWeight = "STARTSCREEN_SHEET_ADD_BODY_WEIGHT"
    case addFixedBar = "STARTSCREEN_SHEET_ADD_FIXED_BAR"
    case addFreeWeight = "STARTSCREEN_SHEET_ADD_FREE_WEIGHT"
    case addLoadableBar = "STARTSCREEN_SHEET_ADD_LOADABLE_BAR"

    fileprivate var isOnItsOwn: Bool {
        switch self {
        case .reminderHour, .pair, .parts, .deleted, .duration, .mealNote, .shareTo, .importPlan: true
        case .assessment, .addBodyWeight, .addFixedBar, .addFreeWeight, .addLoadableBar: true
        default: false
        }
    }
}

struct SheetMomentScreen: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: SheetMoment

    @State private var report: ReportFlow?

    var body: some View {
        if moment.isOnItsOwn || moment == .report {
            Color.canvas.ignoresSafeArea().task { await open() }
        } else {
            SheetPage(builder: builder, router: router, moment: moment)
        }
    }

    /// After the cover this stands in has arrived.
    private func open() async {
        try? await Task.sleep(for: .milliseconds(700))
        if moment == .report {
            let flow = ReportFlow(interactor: builder.interactor, router: CoreRouter(router: router, builder: builder))
            report = flow
            flow.start(ReportedContent(type: .session, id: "sample", authorUserId: nil, noun: String(localized: "workout")))
            return
        }
        let builder = builder
        let moment = moment
        router.showScreen(moment == .duration ? .sheetConfig(config: .half) : .sheet) { router in
            SheetAlone(builder: builder, router: router, moment: moment)
        }
    }
}

// MARK: - Over the page that opens them

/// A page that waits until it has arrived, then opens its sheet.
private struct OpenedPage<Presenter: AnyObject, Page: View>: View {
    let make: @MainActor () -> Presenter
    let open: @MainActor (Presenter) -> Void
    @ViewBuilder let page: (Presenter) -> Page

    @State private var presenter: Presenter?

    var body: some View {
        if let presenter {
            page(presenter).task {
                try? await Task.sleep(for: .milliseconds(700))
                open(presenter)
            }
        } else {
            Color.canvas.onAppear { presenter = make() }
        }
    }
}

private struct SheetPage: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: SheetMoment

    private var coreRouter: CoreRouter { CoreRouter(router: router, builder: builder) }
    private var interactor: CoreInteractor { builder.interactor }
    /// Held here because nothing on the page keeps it.
    private static var offer: ScreenshotOffer?

    private var dinner: AddMealDelegate {
        AddMealDelegate(mealLog: MealLogModel(authorId: "sample", dayKey: Date().dayKey, date: Date(), items: []))
    }

    var body: some View {
        switch moment {
        case .stepGoal:
            OpenedPage(
                make: { StepsPresenter(interactor: interactor, router: coreRouter) },
                open: { $0.isChangingGoal = true },
                page: { StepsView(presenter: $0, delegate: StepsDelegate()) }
            )
        case .recipeMethod:
            OpenedPage(
                make: { CreateRecipePresenter(interactor: interactor, router: coreRouter, delegate: CreateRecipeDelegate(name: "Chicken Chili")) },
                open: { $0.isShowingMethod = true },
                page: { CreateRecipeView(presenter: $0) }
            )
        case .copyDay:
            OpenedPage(
                make: { TimelineActionsPresenter(interactor: interactor, router: coreRouter) },
                open: { $0.isChoosingCopyDestination = true },
                page: { TimelineActionsView(presenter: $0, delegate: TimelineActionsDelegate()) }
            )
        case .whyProtein:
            OpenedPage(
                make: {
                    YourPlanPresenter(
                        interactor: YourPlanSample(base: interactor, moment: .split), router: coreRouter, delegate: YourPlanDelegate()
                    )
                },
                open: { $0.isWhyProteinShown = true },
                page: { YourPlanPartView(part: .split, presenter: $0) }
            )
        case .mealSearch:
            OpenedPage(
                make: { AddMealPresenter(interactor: interactor, router: coreRouter, delegate: dinner) },
                open: { presenter in
                    presenter.search.text = "chicken"
                    presenter.search.onTextChanged()
                },
                page: { AddMealView(presenter: $0, delegate: dinner, scanner: { builder.barcodeScannerView(router: router, delegate: $0) }) }
            )
        case .scanBarcode, .scanAmount, .scanUnknown, .scanNone, .scanType, .scanLabel, .mealCamera: camera
        case .feedback, .feedbackOffer, .feedbackPicture: feedback
        default: settings
        }
    }

    private var feedback: some View {
        OpenedPage(
            make: { SettingsPresenter(interactor: interactor, router: coreRouter) },
            open: { presenter in
                guard moment != .feedback else {
                    presenter.onSupportPressed()
                    return
                }
                let offer = ScreenshotOffer(builder: builder)
                Self.offer = offer
                offer.onScreenshotTaken()
                if moment == .feedbackPicture { offer.onOfferPressed() }
            },
            page: { SettingsView(presenter: $0) }
        )
    }

    @ViewBuilder private var camera: some View {
        switch moment {
        case .scanLabel:
            OpenedPage(
                make: { CreateFoodPresenter(interactor: interactor, router: coreRouter, delegate: CreateFoodDelegate(name: "Vanilla Skyr")) },
                open: { presenter in
                    #if !targetEnvironment(macCatalyst)
                    presenter.onPhotographLabelPressed()
                    #endif
                },
                page: { CreateFoodView(presenter: $0, scanner: { builder.barcodeScannerView(router: router, delegate: $0) }) }
            )
            .environment(\.showsSampleCamera, true)
        default:
            OpenedPage(
                make: { AddMealPresenter(interactor: interactor, router: coreRouter, delegate: dinner) },
                open: { presenter in
                    switch moment {
                    case .mealCamera: Task { await presenter.openMealCamera() }
                    default: presenter.onBarcodePressed()
                    }
                    if moment == .scanAmount { presenter.scannerDelegate.onFoodFound?(FoodModel.mocks[0]) }
                },
                page: { AddMealView(presenter: $0, delegate: dinner, scanner: scanner) }
            )
            .environment(\.showsSampleCamera, moment != .scanNone)
        }
    }

    /// Already at the moment that is wanted.
    @ViewBuilder
    private func scanner(_ delegate: BarcodeScannerDelegate) -> some View {
        #if !targetEnvironment(macCatalyst)
        let lookup = ScannerSample(base: interactor)
        let presenter = BarcodeScannerPresenter(
            interactor: lookup,
            router: coreRouter,
            delegate: delegate
        )
        BarcodeScannerView(presenter: presenter, delegate: delegate).onAppear {
            switch moment {
            case .scanUnknown: presenter.onBarcodeDetected("5690527104")
            case .scanType: presenter.onManualEntryPressed()
            default: break
            }
        }
        #endif
    }

    @ViewBuilder private var settings: some View {
        switch moment {
        case .setting:
            OpenedPage(
                make: { SettingsPresenter(interactor: interactor, router: coreRouter) },
                open: { $0.openKey = .rest },
                page: { SettingsView(presenter: $0) }
            )
        case .expenditureStart:
            OpenedPage(
                make: { ExpenditureSettingsPresenter(interactor: interactor, router: coreRouter) },
                open: { $0.isChoosingStartDate = true },
                page: { ExpenditureSettingsView(presenter: $0, delegate: ExpenditureSettingsDelegate()) }
            )
        case .swapAny:
            OpenedPage(
                make: {
                    SwapExercisePickerPresenter(
                        interactor: interactor, router: coreRouter,
                        delegate: SwapExerciseDelegate(replacingId: interactor.allExercises.first?.id), onSelect: { _ in }
                    )
                },
                open: { $0.onAnyPressed() },
                page: { SwapExercisePickerView(presenter: $0) }
            )
        case .importCheck:
            OpenedPage(
                make: { ImportProgramPresenter(interactor: interactor, router: coreRouter, delegate: ImportProgramDelegate()) },
                open: { $0.onFileImported(Result { try Self.planFile() }) },
                page: { ImportProgramView(presenter: $0) }
            )
        default:
            OpenedPage(
                make: { TimerDurationPresenter(interactor: interactor, router: coreRouter) },
                open: { presenter in
                    if moment == .timerLength {
                        presenter.onEditPressed(type: .compoundUpper)
                    } else {
                        presenter.onAddExerciseTimerPressed()
                    }
                },
                page: { TimerDurationView(presenter: $0, delegate: TimerDurationDelegate()) }
            )
        }
    }
}

extension SheetPage {
    /// A plan of one day, with a name the library doesn't know.
    fileprivate static func planFile() throws -> URL {
        let text = """
        Sample Program,,,,,,,,,,,,,
        ,,,,,,,,,,,,,
        Build,,,,,,,,,,,,,
        Day,Exercise,Last-Set Intensity Technique,Warm-up Sets,Working Sets,Reps,Early Set RPE,Last Set RPE,Rest,Substitution Option 1,Substitution Option 2,Notes,Set 1,Set 2
        Week 1,,,,,,,,,,,,,
        Upper,Barbell Bench Press,N/A,2,3,6-8,~8,~9,~3 min,,,,,
        ,Barbell Curl,N/A,1,3,10-12,~9,~10,~2 min,,,,,
        ,Zercher Something,N/A,1,2,8-10,~9,~10,~2 min,,,,,
        """
        let url = URL.temporaryDirectory.appending(path: "Sample Program.csv")
        try Data(text.utf8).write(to: url)
        return url
    }
}

// MARK: - On their own

private struct SheetAlone: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: SheetMoment

    @State private var hours = 1
    @State private var minutes = 5

    var body: some View {
        switch moment {
        case .reminderHour: ReminderHourSheet(hour: 18) { _ in }
        case .duration: WorkoutSessionDurationSheet(hours: $hours, minutes: $minutes) { }
        case .mealNote: MealNoteSheet(note: "") { _ in }
        case .shareTo:
            builder.shareToFollowerView(router: router, delegate: ShareToFollowerDelegate(payload: .template(.mock)))
        case .importPlan: builder.importProgramView(router: router, delegate: ImportProgramDelegate())
        case .assessment: builder.exerciseAssessmentView(router: router, delegate: ExerciseAssessmentDelegate())
        case .pair, .parts, .deleted: history
        default: kit
        }
    }

    @ViewBuilder private var kit: some View {
        switch moment {
        case .addBodyWeight:
            builder.addBodyWeightView(router: router, delegate: AddBodyWeightDelegate(bodyWeight: .constant(.mock), unit: .kilograms))
        case .addFixedBar:
            builder.addFixedWeightBarView(
                router: router, delegate: AddFixedWeightBarDelegate(fixedWeightBar: .constant(.mock), unit: .kilograms)
            )
        case .addFreeWeight:
            builder.addFreeWeightView(router: router, delegate: AddFreeWeightDelegate(freeWeight: .constant(.mock), unit: .kilograms))
        default:
            builder.addLoadableBarView(router: router, delegate: AddLoadableBarDelegate(loadableBar: .constant(.mock), unit: .kilograms))
        }
    }

    // MARK: - Past workouts

    @ViewBuilder private var history: some View {
        let presenter = WorkoutHistoryPresenter(
            interactor: builder.interactor, router: CoreRouter(router: router, builder: builder)
        )
        if moment == .deleted {
            DeletedWorkoutsSheet(presenter: withDeleted(presenter))
        } else {
            WorkoutPairSheet(presenter: presenter, pair: moment == .pair ? twice : parts)
        }
    }

    private func withDeleted(_ presenter: WorkoutHistoryPresenter) -> WorkoutHistoryPresenter {
        let sample = FinishedMomentScreen.sample(authorId: "", isLeftRunning: false)
        presenter.deleted = [
            DeletedWorkout(session: sample, deletedAt: Date().addingTimeInterval(-2 * 86_400)),
            DeletedWorkout(session: copy(of: sample, id: "older", name: "Leg Day A", after: -86_400 * 9), deletedAt: Date().addingTimeInterval(-24 * 86_400))
        ]
        return presenter
    }

    private var twice: WorkoutPair {
        let sample = FinishedMomentScreen.sample(authorId: "", isLeftRunning: false)
        return WorkoutPair(first: sample, second: copy(of: sample, id: "again", name: sample.name, after: 60, exercises: 2), kind: .twice)
    }

    private var parts: WorkoutPair {
        let sample = FinishedMomentScreen.sample(authorId: "", isLeftRunning: false)
        return WorkoutPair(first: sample, second: copy(of: sample, id: "part", name: sample.name, after: 54 * 60, exercises: 1), kind: .parts)
    }

    private func copy(
        of session: WorkoutSessionModel, id: String, name: String, after seconds: TimeInterval, exercises: Int = 4
    ) -> WorkoutSessionModel {
        let start = session.dateCreated.addingTimeInterval(seconds)
        return WorkoutSessionModel(
            id: id, authorId: session.authorId, name: name, dateCreated: start,
            endedAt: start.addingTimeInterval(40 * 60), exercises: Array(session.exercises.prefix(exercises))
        )
    }
}

#Preview("Step Goal") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    return RouterView { router in SheetMomentScreen(builder: builder, router: router, moment: .stepGoal) }
}

#Preview("Twice") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    return RouterView { router in SheetMomentScreen(builder: builder, router: router, moment: .pair) }
}

#if !targetEnvironment(macCatalyst)
/// The app's own interactor, but no barcode is known to it.
@MainActor
private struct ScannerSample: BarcodeScannerInteractor {
    let base: CoreInteractor

    func trackEvent(eventName: String, parameters: [String: Any]?, type: LogType) { base.trackEvent(eventName: eventName, parameters: parameters, type: type) }
    func trackEvent(event: AnyLoggableEvent) { base.trackEvent(event: event) }
    func trackEvent(event: LoggableEvent) { base.trackEvent(event: event) }
    func trackScreenEvent(event: LoggableEvent) { base.trackScreenEvent(event: event) }
    func playHaptic(option: HapticOption) { base.playHaptic(option: option) }
    func showAppToast(_ toast: AppToast) { base.showAppToast(toast) }

    var currentUser: UserModel? { base.currentUser }
    var cameraPermission: CameraAccess { base.cameraPermission }
    func requestCameraPermission() async -> Bool { await base.requestCameraPermission() }
    func openAppSettings() { base.openAppSettings() }
    func analyzeNutritionLabel(text: String) async throws -> String { try await base.analyzeNutritionLabel(text: text) }
    func saveFood(_ ingredient: FoodModel) async throws { }
    func lookupBarcode(_ code: String) async throws -> FoodModel { throw OFFError.productNotFound }
    func findLocalFood(withBarcode barcode: String) -> FoodModel? { nil }
}
#endif
