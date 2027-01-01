//
//  NutritionView.swift
//  Compound
//
//  Created by Andrew Coyle on 25/09/2025.
//

import SwiftUI

struct NutritionDelegate {
    var eventParameters: [String: Any]? {
        nil
    }
}

/// A day of food: its meals as plates, two across, the days as rings above them, and what is left to
/// eat on the card at the foot.
struct NutritionView: View {

    @State var presenter: NutritionPresenter
    let delegate: NutritionDelegate

    private let profileTransitionId = "profile_button_transition"
    private let calendarTransitionId = "calendar_button_transition"

    @Namespace private var namespace
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // Drawn again each minute: the meal on offer, and the day itself, depend on the time.
        TimelineView(.everyMinute) { _ in
            screen
        }
        .onAppear { presenter.onViewAppear(delegate: delegate) }
        .onDisappear { presenter.onViewDisappear(delegate: delegate) }
    }

    private var screen: some View {
        ScrollView {
            VStack(spacing: PlateMetrics.gap) {
                if presenter.isOffline {
                    OfflineNote(text: String(localized: "Offline, and everything still works. What you log is saved on this iPhone and sent when you're back."))
                }
                ForEach(presenter.keptPhotosShown) { photo in
                    KeptPhotoPlate(photo: photo, isOffline: presenter.isOffline) {
                        presenter.onKeptPhotoPressed(photo)
                    } onDelete: {
                        presenter.onKeptPhotoDeleted(photo)
                    }
                }
                if let twin = presenter.twin {
                    MealTwinCard(twin: twin) {
                        presenter.onRemoveTwinPressed(twin)
                    } onHadBoth: {
                        presenter.onHadBothPressed(twin)
                    }
                }
                if presenter.offersMealReminders {
                    MealRemindersCard { accepted in
                        Task { await presenter.onMealRemindersAnswered(accepted: accepted) }
                    }
                }
                // At the largest sizes the bars would give the card half the screen, so they are on the page.
                if dynamicTypeSize.isAccessibilitySize, let target = presenter.dailyTarget, presenter.showsMacros {
                    macros(target).padding(PlateMetrics.padding).plateSurface()
                }
                day
                    // Another day is another grid, so that its plates come in from their side.
                    .id(presenter.dayKey)
                library
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
            .reducedMotionAnimation(.plate, value: presenter.plates.map(\.id))
            .reducedMotionAnimation(.plate, value: presenter.offersMealReminders)
        }
        .scrollIndicators(.hidden)
        .background(Color.canvas)
        .environment(\.plateZoom, namespace)
        .navigationTitle(Text(verbatim: presenter.title))
        .toolbarTitleDisplayMode(.inlineLarge)
        .toolbar { toolbarContent }
        .safeAreaBar(edge: .top) {
            if presenter.showCalendarWeekBanner { strip }
        }
        .footCard(phase: presenter.dailyTarget == nil, foldsBesideTab: true) { foot }
    }

    private var strip: some View {
        DayStrip(
            selection: Binding(
                get: { Calendar.current.startOfDay(for: presenter.selectedDate) },
                set: { presenter.onDayPicked($0) }
            ),
            today: Calendar.current.startOfDay(for: Date()),
            markers: presenter.calorieMarkersByDay()
        )
        // As wide as the plates, and clear of the column's sides: touching them, it would run on past them.
        .frame(maxWidth: ContentWidth.readable - 2 * Spacing.l)
    }

    // MARK: - The day

    @ViewBuilder
    private var day: some View {
        let plates = presenter.plates
        if plates.isEmpty {
            EmptyPlate(
                title: String(localized: "Nothing Logged"),
                detail: String(localized: "Meals you log for this day appear here."),
                actionTitle: String(localized: "Log Meal"),
                scene: .dish
            ) {
                presenter.onLogMealPressed()
            }
            .settles(0, from: presenter.side)
        } else {
            PlateGrid {
                ForEach(Array(plates.enumerated()), id: \.element.id) { index, plate in
                    PouringPlate(isFilled: plate.isFilled) {
                        if let meal = plate.meal { mealPlate(meal) }
                    } missing: {
                        if let offer = plate.offer { offerPlate(offer) } else { DashedOutline() }
                    }
                    .settles(index, from: presenter.side)
                }
            }
            if !presenter.deletedToday.isEmpty {
                Text("The space closes when you leave this screen.")
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if presenter.hasMeals {
                Button("Copy or Clear Day") { presenter.onTimelineActionsPressed() }
                    .buttonStyle(.plateQuietWide)
            }
        }
    }

    private func mealPlate(_ meal: MealLogModel) -> some View {
        MealPlate(meal: meal, shows: presenter.mealPlateShows) {
            presenter.onViewMealPressed(meal, namespace: namespace)
        }
        .contextMenu {
            if meal.isHealthKitImport {
                Button("View Meal", systemImage: Symbol.meal) {
                    presenter.onViewMealPressed(meal, namespace: namespace)
                }
            } else {
                Button("Edit Meal", systemImage: Symbol.edit) {
                    presenter.onViewMealPressed(meal, namespace: namespace)
                }
            }
            Button("Log Meal Again", systemImage: Symbol.logAgain) {
                presenter.onLogAgainPressed(meal)
            }
            Button("Delete Meal", systemImage: Symbol.delete, role: .destructive) {
                presenter.onDeleteMealPressed(meal)
            }
        }
    }

    @ViewBuilder
    private func offerPlate(_ offer: NutritionPresenter.Offer) -> some View {
        switch offer {
        case .mealAgain(let again):
            AddPlate(
                title: presenter.title(of: again),
                figure: again.meal.totalCalories.formatted(.number.precision(.fractionLength(0))),
                unit: "kcal",
                detail: again.meal.items.map(\.displayName).formatted(.list(type: .and, width: .narrow))
            ) {
                presenter.onOfferPressed(offer)
            }
            .accessibilityHint(Text("Log \(again.name.title)"))
        case .putBack(let meal):
            PutBackPlate(name: meal.plateTitle) { presenter.onOfferPressed(offer) }
        case .dayBefore(let meals):
            AddPlate(
                title: presenter.dayBeforeTitle,
                figure: meals.reduce(0) { $0 + $1.totalCalories }.formatted(.number.precision(.fractionLength(0))),
                unit: "kcal",
                detail: String(localized: "\(meals.count) meals"),
                symbol: Symbol.duplicate
            ) {
                presenter.onOfferPressed(offer)
            }
        }
    }

    // MARK: - Library

    /// The foods and recipes the user has made, and the day's figures when there are no bars to tap for them.
    private var library: some View {
        PlateGrid(columns: presenter.showsMacros ? 2 : 3) {
            LinkPlate(title: String(localized: "Your Foods"), symbol: Symbol.food) {
                presenter.onFoodsPressed()
            }
            LinkPlate(title: String(localized: "Your Recipes"), symbol: Symbol.recipe) {
                presenter.onRecipesPressed()
            }
            if !presenter.showsMacros {
                LinkPlate(title: String(localized: "Nutrition Overview"), symbol: Symbol.nutrition) {
                    presenter.onNutritionOverviewPressed()
                }
            }
        }
    }

    // MARK: - The foot

    private var foot: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            if presenter.showsFigure {
                let figure = presenter.figure
                FootFigure(
                    figure: figure.calories.formatted(.number.precision(.fractionLength(0))),
                    detail: figure.label,
                    method: figure.kind == .eaten ? nil : .calorieAdherenceBand
                ) {
                    logButtons
                }
            } else {
                HStack(spacing: Spacing.s) { logButtons }
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            if let target = presenter.dailyTarget {
                if !dynamicTypeSize.isAccessibilitySize { macros(target).leftOutWhenFolded() }
            } else {
                setTargets.leftOutWhenFolded()
            }
        }
    }

    @ViewBuilder
    private var logButtons: some View {
        #if !targetEnvironment(macCatalyst)
        Button("Scan Barcode", systemImage: Symbol.barcode) { presenter.onLogMealPressed(mode: .barcode) }
            .buttonStyle(.plateRound)
            .leftOutWhenFolded()
        #endif
        Button("Photograph a Meal", systemImage: Symbol.camera) { presenter.onLogMealPressed(mode: .photo) }
            .buttonStyle(.plateRound)
            .leftOutWhenFolded()
        Button("Log") { presenter.onLogMealPressed() }
            .buttonStyle(.platePrimary)
            .accessibilityLabel("Log Meal")
    }

    @ViewBuilder
    private func macros(_ target: DailyMacroTarget) -> some View {
        if presenter.showsMacros {
            Button { presenter.onNutritionOverviewPressed() } label: {
                MacroBars(
                    eaten: MacroBars.Amounts(presenter.dailyTotals),
                    targets: MacroBars.Amounts(target),
                    shown: presenter.macrosShown
                )
                .contentShape(.rect)
            }
            .buttonStyle(.platePress)
            .accessibilityHint("Nutrition Overview")
        }
    }

    private var setTargets: some View {
        HStack(spacing: Spacing.m) {
            Text("Set targets to see what is left.")
                .plateFont(.detail)
                .foregroundStyle(.inkSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Set Targets") { presenter.onSetTargetsPressed() }
                .buttonStyle(.plateQuiet)
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        AskCoachToolbarItem { presenter.onAskCoachPressed() }
        ToolbarSpacer(.fixed, placement: .topBarTrailing)

        ToolbarItem(placement: .topBarTrailing) {
            Button {
                presenter.onCalendarPressed(transitionId: calendarTransitionId, namespace: namespace)
            } label: {
                Image(systemName: Symbol.calendar)
            }
            .accessibilityLabel("Show calendar")
            .matchedTransitionSource(id: calendarTransitionId, in: namespace)
        }
        ToolbarSpacer(.fixed, placement: .topBarTrailing)

        ToolbarItem(placement: .topBarTrailing) {
            ProfileButton(
                action: {
                    presenter.onProfilePressed(transitionId: profileTransitionId, namespace: namespace)
                },
                imageUrl: presenter.userImageUrl
            )
            .matchedTransitionSource(id: profileTransitionId, in: namespace)
        }
    }
}

extension MacroBars.Amounts {
    init(_ macros: DailyMacroTarget?) {
        self.init(
            protein: macros?.proteinGrams ?? 0,
            carbs: macros?.carbGrams ?? 0,
            fat: macros?.fatGrams ?? 0
        )
    }
}

extension CoreRouter {
    func showNutritionView() {
        router.showScreen(.push) { router in
            builder.nutritionView(delegate: NutritionDelegate(), router: router)
        }
    }
}

extension CoreBuilder {
    func nutritionView(delegate: NutritionDelegate, router: AnyRouter) -> some View {
        NutritionView(
            presenter: NutritionPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }
}

#Preview("No Meals") {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    let delegate = NutritionDelegate()
    RouterView { router in
        builder.nutritionView(delegate: delegate, router: router)
    }
    
}

#Preview("With Meals") {
    let container = DevPreview.shared.container()
    
    let meals = MealLogModel.previewWeekMealsByDay.values.flatMap { $0 }
    let mealLogSyncEngine = CollectionSyncEngine<MealLogModel>(
        remote: MockRemoteCollectionService(collection: meals),
        managerKey: Keys.mealLogManagerKey,
        enableLocalPersistence: false,
        logger: nil
    )
    let draftMealPersistence = MockLocalDocumentPersistence<MealLogModel>()
    let mealLogManager = MealLogManager(draftMealLogPersistence: draftMealPersistence, mealLogSyncEngine: mealLogSyncEngine)
    container.register(MealLogManager.self, service: mealLogManager)
    
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    let delegate = NutritionDelegate()
    return RouterView { router in
        builder.nutritionView(delegate: delegate, router: router)
    }
    .task {
        await mealLogManager.signIn(userId: UserModel.mock.userId)
    }
}
