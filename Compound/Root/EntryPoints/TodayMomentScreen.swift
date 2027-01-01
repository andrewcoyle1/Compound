//
//  TodayMomentScreen.swift
//  Compound
//
//  Today after enough was logged for its circles to stack, at ten past two in the afternoon whatever the time is.
//

import SwiftUI

/// Named by the launch argument that opens it, which `scripts/screenshots.sh` finds here.
enum TodayScreenMoment: String, CaseIterable {
    /// Seven things, so the two meals in a row are stacked.
    case stacked = "STARTSCREEN_TODAY_STACKED"
    /// The same day with that stack open, on the lunch.
    case lunch = "STARTSCREEN_TODAY_LUNCH"
    /// Nine things, so the earliest are stacked too.
    case busy = "STARTSCREEN_TODAY_BUSY"
    case busyOpen = "STARTSCREEN_TODAY_BUSY_OPEN"
    /// The most that is likely to fan out at once.
    case fiveOpen = "STARTSCREEN_TODAY_FIVE_OPEN"
    case dish = "STARTSCREEN_TODAY_DISH"
    case night = "STARTSCREEN_TODAY_NIGHT"
    case onlyCalories = "STARTSCREEN_TODAY_ONLY_CALORIES"
}

struct TodayMomentScreen: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: TodayScreenMoment

    @State private var isReady = false

    var body: some View {
        if isReady {
            TodayView(
                presenter: TodayPresenter(
                    interactor: builder.interactor,
                    router: CoreRouter(router: router, builder: builder),
                    now: { at(14, 10) }
                ),
                delegate: TodayDelegate(opensOn: opensOn),
                workoutStage: { builder.todaysWorkoutStage(router: router, delegate: $0) },
                weekCard: { builder.workoutStreakCardView(router: router, delegate: $0) }
            )
        } else {
            ProgressView().task {
                await log()
                isReady = true
            }
        }
    }

    private var opensOn: ((TodayMoment.Kind) -> Bool)? {
        let id: String
        switch moment {
        case .stacked, .busy: return nil
        case .lunch, .onlyCalories: id = "lunch"
        case .dish: id = "breakfast"
        case .busyOpen, .fiveOpen: id = "apple"
        case .night: id = "night"
        }
        return { kind in
            if case .meal(let meal) = kind { meal.mealId == id } else { false }
        }
    }

    // MARK: - What was logged

    private func at(_ hour: Int, _ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: .now) ?? .now
    }

    private var authorId: String { builder.interactor.currentUser?.userId ?? MealLogModel.mock.authorId }

    private func log() async {
        let interactor = builder.interactor
        for meal in interactor.userMeals where meal.dayKey == Date.now.dayKey {
            try? await interactor.deleteMealAndSync(id: meal.mealId, dayKey: meal.dayKey, authorId: meal.authorId)
        }
        for meal in meals { try? await interactor.saveMeal(meal) }
        // The sample data has a weigh-in at the time it is now, and the strip shows the day's latest.
        for entry in interactor.bodyMeasurements where Calendar.current.isDateInToday(entry.date) {
            try? await interactor.deleteWeightEntry(entryId: entry.id)
        }
        try? await interactor.saveBodyMeasurement(bodyMeasurement: BodyMeasurementEntry(authorId: authorId, weightKg: 80.4, date: at(moment.isBusy ? 6 : 9, 30)))
        if moment.isBusy, moment != .fiveOpen {
            try? await interactor.saveWorkoutSession(WorkoutSessionModel(authorId: authorId, name: "Pull Day A", dateCreated: at(11, 45), endedAt: at(12, 30), exercises: []))
        }
    }

    private var meals: [MealLogModel] {
        let night = meal("night", at(1, 37), [food("Cereal", 60, [228, 5, 50, 2]), food("Oat Milk", 200, [92, 2, 13, 3])])
        let pancakes = food("Pancakes", 180, [410, 12, 60, 13])
        let lunch = moment == .onlyCalories ? [lunchOut] : lunchFoods
        guard moment.isBusy else {
            return [night, meal("breakfast", at(9, 36), [pancakes]), meal("lunch", at(13, 52), lunch)]
        }
        let shake = moment == .fiveOpen ? [meal("shake", at(9, 50), [food("Protein Shake", 330, [160, 30, 6, 2])])] : []
        return shake + [
            meal("early", at(6, 5), [food("Banana", 120, [105, 1, 27, 0])]),
            meal("breakfast", at(7, 5), [food("Oatmeal", 80, [300, 10, 50, 6]), food("Blueberries", 100, [57, 1, 14, 0])]),
            meal("lunch", at(12, 55), [food("Chicken Breast", 200, [330, 62, 0, 7]), food("White Rice", 250, [325, 7, 70, 1]), food("Broccoli", 120, [41, 3, 8, 0])]),
            meal("yogurt", at(13, 20), [food("Greek Yogurt", 150, [146, 15, 6, 7])]),
            meal("apple", at(13, 50), [food("Apple", 150, [78, 0, 21, 0])])
        ]
    }

    private var lunchFoods: [MealItemModel] {
        [
            food("Boiled Potatoes", 150, [104, 2, 24, 0]), food("Carrots", 40, [16, 0, 4, 0]), food("Celery", 30, [4, 0, 1, 0]),
            food("Roast Beef", 260, [540, 62, 0, 32]), food("Crusty Bread", 160, [412, 14, 80, 3]), food("Red Lentils", 270, [310, 24, 54, 1]),
            food("Cheddar", 50, [200, 12, 0, 17]), food("Butter", 21, [151, 0, 0, 17])
        ]
    }

    private var lunchOut: MealItemModel {
        MealItemModel(itemId: "out", sourceType: .quickAdd, sourceId: "out", displayName: "Lunch Out", amount: 1, unit: "serving", nutrients: [.calories: 850])
    }

    private func meal(_ id: String, _ date: Date, _ items: [MealItemModel]) -> MealLogModel {
        MealLogModel(mealId: id, authorId: authorId, dayKey: date.dayKey, date: date, items: items)
    }

    /// Its grams, then its calories, protein, carbs and fat.
    private func food(_ name: String, _ grams: Double, _ figures: [Double]) -> MealItemModel {
        MealItemModel(
            itemId: name, sourceType: .ingredient, sourceId: name, displayName: name, amount: grams, unit: "g", resolvedGrams: grams,
            nutrients: [.calories: figures[0], .protein: figures[1], .carbs: figures[2], .fatTotal: figures[3]]
        )
    }
}

private extension TodayScreenMoment {
    var isBusy: Bool { [.busy, .busyOpen, .fiveOpen].contains(self) }
}

#Preview("Stacked") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in TodayMomentScreen(builder: builder, router: router, moment: .stacked) }
}

#Preview("Lunch") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in TodayMomentScreen(builder: builder, router: router, moment: .lunch) }
}
