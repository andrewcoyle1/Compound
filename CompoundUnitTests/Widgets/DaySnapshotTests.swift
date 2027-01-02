//
//  DaySnapshotTests.swift
//  CompoundUnitTests
//
//  The What's Next widget: which face it shows through a day, what the app writes for it, and the meal its
//  button logs.
//

import Foundation
import Testing
@testable import Compound

@MainActor
struct DaySnapshotTests {

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        calendar.firstWeekday = 2
        return calendar
    }

    private var calendar: Calendar { Self.calendar }

    /// Wednesday 6 January 2027, unless another day of that month is given.
    private func at(_ hour: Int, _ minute: Int = 0, day: Int = 6) -> Date {
        calendar.date(from: DateComponents(year: 2027, month: 1, day: day, hour: hour, minute: minute))!
    }

    private func snapshot(_ change: (inout DaySnapshot) -> Void = { _ in }) -> DaySnapshot {
        var snapshot = DaySnapshot(day: at(0))
        snapshot.targets = Array(repeating: DaySnapshot.Target(calories: 2_300, protein: 160), count: 7)
        change(&snapshot)
        return snapshot
    }

    private func face(_ snapshot: DaySnapshot, _ date: Date, off: Set<DaySnapshot.Tile> = []) -> DaySnapshot.Face {
        snapshot.face(at: date, tiles: Set(DaySnapshot.Tile.allCases).subtracting(off), calendar: calendar)
    }

    // MARK: - Through a day

    @Test("Test The Faces Of A Day With Nothing Logged")
    func testTheFacesOfADayWithNothingLogged() {
        let faces = [3, 4, 9, 10, 11, 15, 16, 17, 21, 22].map { face(snapshot(), at($0)) }

        #expect(faces == [
            .quiet(next: .breakfast), .weighIn, .weighIn, .meal(.breakfast), .meal(.lunch), .meal(.lunch),
            .left, .meal(.dinner), .meal(.dinner), .left
        ])
    }

    @Test("Test A Weigh In Is Not Asked For Once Weighed Or Once Something Is Eaten")
    func testAWeighInIsNotAskedForOnceWeighedOrOnceSomethingIsEaten() {
        #expect(face(snapshot { $0.weighInDays = [at(0)] }, at(7)) == .meal(.breakfast))
        #expect(face(snapshot { $0.hasEaten = true }, at(7)) == .meal(.breakfast))
    }

    /// As the weigh-in reminder does.
    @Test("Test A Weigh In Stops At Enough In The Week And Starts Again In The Next")
    func testAWeighInStopsAtEnoughInTheWeekAndStartsAgainInTheNext() {
        let enough = snapshot { $0.weighInDays = [at(0, day: 4), at(0, day: 5)]; $0.enoughWeighIns = 2 }

        #expect(face(enough, at(7)) == .meal(.breakfast))
        #expect(face(enough, at(7, day: 11)) == .weighIn)
        var goesOn = enough
        goesOn.stopsAtEnough = false
        #expect(face(goesOn, at(7)) == .weighIn)
    }

    @Test("Test A Weekend Can Be Left Out Of Weighing In")
    func testAWeekendCanBeLeftOutOfWeighingIn() {
        let skips = snapshot { $0.skipsWeekends = true }

        #expect(face(skips, at(7)) == .weighIn)
        #expect(face(skips, at(7, day: 9)) == .meal(.breakfast))
    }

    @Test("Test A Logged Meal Gives Way To What Is Left Then To A Finished Day")
    func testALoggedMealGivesWayToWhatIsLeftThenToAFinishedDay() {
        #expect(face(snapshot { $0.loggedMeals = [.breakfast]; $0.hasEaten = true }, at(9)) == .left)
        #expect(face(snapshot { $0.loggedMeals = [.dinner]; $0.hasEaten = true }, at(20)) == .done)
        // Breakfast is logged on most days and isn't yet.
        let missing = snapshot { $0.loggedMeals = [.dinner]; $0.hasEaten = true; $0.habitualMeals = [.breakfast, .dinner] }
        #expect(face(missing, at(20)) == .left)
    }

    @Test("Test The Next Day Starts Empty")
    func testTheNextDayStartsEmpty() {
        let full = snapshot {
            $0.loggedMeals = [.breakfast, .lunch, .dinner]
            $0.hasEaten = true
            $0.eatenCalories = 2_200
            $0.weighInDays = [at(0)]
            $0.weight = "82.1 kg"
            $0.targets[1] = DaySnapshot.Target(calories: 1_900, protein: 160)
        }

        let tomorrow = full.on(at(8, day: 7), calendar: calendar)

        #expect(face(full, at(7, day: 7)) == .weighIn)
        #expect(tomorrow.eatenCalories == 0)
        #expect(tomorrow.weight == nil)
        #expect(tomorrow.target?.calories == 1_900)
        // After a week without the app there is no target to show, rather than an old one.
        #expect(full.on(at(8, day: 14), calendar: calendar).target == nil)
    }

    // MARK: - Switched off

    @Test("Test A Switched Off Weigh In Leaves The Morning To Breakfast")
    func testASwitchedOffWeighInLeavesTheMorningToBreakfast() {
        #expect(face(snapshot(), at(7), off: [.weighIn]) == .meal(.breakfast))
    }

    @Test("Test With Only Meals On It Says Which Is Next")
    func testWithOnlyMealsOnItSaysWhichIsNext() {
        let logged = snapshot { $0.loggedMeals = [.breakfast]; $0.hasEaten = true }

        #expect(face(logged, at(9), off: [.left]) == .quiet(next: .lunch))
        #expect(face(logged, at(9), off: [.left, .lunch]) == .quiet(next: .dinner))
        #expect(face(logged, at(9), off: Set(DaySnapshot.Tile.allCases)) == .quiet(next: nil))
    }

    // MARK: - Left alone

    @Test("Test Breaks Days Off And Training Only Ask For Nothing")
    func testBreaksDaysOffAndTrainingOnlyAskForNothing() {
        #expect(face(snapshot { $0.quietUntil = at(0, day: 9) }, at(12)) == .onBreak(until: at(0, day: 9)))
        #expect(face(snapshot { $0.quietUntil = .distantFuture }, at(12)) == .onBreak(until: nil))
        #expect(face(snapshot { $0.quietUntil = at(0) }, at(12)) == .meal(.lunch))
        #expect(face(snapshot { $0.isTrainingOnly = true }, at(7)) == .trainingOnly)
        // Wednesday. A day off is from food, not from the scale.
        #expect(face(snapshot { $0.dayOff = 4 }, at(12)) == .dayOff)
        #expect(face(snapshot { $0.dayOff = 4 }, at(7)) == .weighIn)
    }

    // MARK: - Logging and Undo

    private let oats = DaySnapshot.UsualMeal(id: "oats", name: "Oats", calories: 420, protein: 14, pictures: [], items: Data())

    @Test("Test Logging Shows Undo For Five Minutes And Counts Once")
    func testLoggingShowsUndoForFiveMinutesAndCountsOnce() throws {
        let logged = try #require(snapshot().logging(oats, for: .breakfast, mealId: "1", at: at(8), calendar: calendar))
        let log = try #require(logged.lastLog)

        #expect(logged.eatenCalories == 420)
        #expect(face(logged, at(8, 4)) == .justLogged(log))
        #expect(face(logged, at(8, 5)) == .left)
        #expect(logged.logging(oats, for: .breakfast, mealId: "2", at: at(8, 1), calendar: calendar) == nil)
    }

    @Test("Test Undo Puts The Day Back And Only For That Meal")
    func testUndoPutsTheDayBackAndOnlyForThatMeal() throws {
        let before = snapshot()
        let logged = try #require(before.logging(oats, for: .breakfast, mealId: "1", at: at(8), calendar: calendar))

        #expect(logged.undoing(mealId: "2") == nil)
        #expect(logged.undoing(mealId: "1") == before)
    }

    @Test("Test The Timeline Turns At Each Hour And When Undo Goes")
    func testTheTimelineTurnsAtEachHourAndWhenUndoGoes() throws {
        let logged = try #require(snapshot().logging(oats, for: .breakfast, mealId: "1", at: at(8), calendar: calendar))

        let dates = DayTimeline.dates(snapshot: logged, now: at(8, 1), calendar: calendar)

        #expect(dates.prefix(5) == [at(8, 1), at(8, 5), at(10), at(11), at(16)])
        #expect(dates.contains(at(0, day: 7)))
        #expect(dates == dates.sorted())
    }

    // MARK: - What the app writes

    private func item(_ name: String, _ calories: Double) -> MealItemModel {
        MealItemModel(
            itemId: "\(name)-item", sourceType: .ingredient, sourceId: name, displayName: name, amount: 100, unit: "g", resolvedGrams: 100,
            nutrients: [.calories: calories, .protein: 10]
        )
    }

    private func meal(_ date: Date, _ items: MealItemModel...) -> MealLogModel {
        MealLogModel(mealId: "\(date.timeIntervalSince1970)", authorId: "user-1", dayKey: date.dayKey, date: date, items: items)
    }

    private func make(_ meals: [MealLogModel], _ measurements: [BodyMeasurementEntry] = [], previous: DaySnapshot? = nil) -> DaySnapshot {
        DaySnapshot.make(
            meals: meals, measurements: measurements, plan: nil, weightUnit: .kilograms, quiet: DaySnapshot.Quiet(), previous: previous,
            now: at(12), calendar: calendar, picture: { $0.displayName }
        )
    }

    @Test("Test The App Writes What Was Eaten And Weighed")
    func testTheAppWritesWhatWasEatenAndWeighed() {
        let made = make(
            [meal(at(8), item("Oats", 300)), meal(at(10, 30, day: 5), item("Eggs", 200))],
            [
                BodyMeasurementEntry(authorId: "user-1", weightKg: 82.1, date: at(7)),
                BodyMeasurementEntry(authorId: "user-1", weightKg: 82.4, date: at(7, day: 4)),
                BodyMeasurementEntry(authorId: "user-1", weightKg: 82.6, date: at(7, day: 3))
            ]
        )

        #expect(made.loggedMeals == [.breakfast])
        #expect(made.eatenCalories == 300)
        #expect(made.weighIns(inWeekOf: at(12), calendar: calendar) == 2)
        #expect(made.weight == Format.weight(kg: 82.1, unit: .kilograms))
        #expect(made.targets.isEmpty)
        #expect(made.habitualMeals == [.breakfast])
    }

    @Test("Test A Meal Is Usual From The Third Time")
    func testAMealIsUsualFromTheThirdTime() throws {
        let twice = [3, 4].map { meal(at(8, day: $0), item("Oats", 300), item("Banana", 120)) }
        let third = meal(at(8, day: 5), item("Oats", 300), item("Banana", 120))

        #expect(make(twice).usualMeals.isEmpty)
        let usual = try #require(make(twice + [third]).usualMeals[.breakfast]?.first)
        #expect(usual.calories == 420)
        #expect(usual.pictures == ["Oats", "Banana"])
        #expect(try JSONDecoder().decode([MealItemModel].self, from: usual.items).map(\.displayName) == ["Oats", "Banana"])
    }

    @Test("Test Undo Outlives The App Being Opened Unless The Meal Went")
    func testUndoOutlivesTheAppBeingOpenedUnlessTheMealWent() {
        let logged = meal(at(11, 58), item("Oats", 420))
        let previous = snapshot().logging(oats, for: .lunch, mealId: logged.mealId, at: logged.date, calendar: calendar)

        #expect(make([logged], previous: previous).lastLog?.mealId == logged.mealId)
        #expect(make([], previous: previous).lastLog == nil)
    }

    @Test("Test Signing Out Takes The Day With It")
    func testSigningOutTakesTheDayWithIt() {
        let defaults = TestManagers.scratchDefaults("day-snapshot")
        DaySnapshotStore.write(snapshot(), to: defaults)
        #expect(DaySnapshotStore.read(from: defaults) == snapshot())

        WidgetSnapshotStore.clear(from: defaults)

        #expect(DaySnapshotStore.read(from: defaults) == nil)
    }

    // MARK: - The button

    @Test("Test The Button Saves The Meal As It Was Shown And Undo Deletes It")
    func testTheButtonSavesTheMealAsItWasShownAndUndoDeletesIt() async throws {
        let container = DevPreview().container()
        container.register(MealLogManager.self, service: await TestManagers.signedInMealLogManager(meals: []))
        container.register(UserManager.self, service: try await TestManagers.signedInUserManager(.mock))
        let interactor = CoreInteractor(container: container)
        let defaults = TestManagers.scratchDefaults("day-button")
        let foods = [item("Widget oats", 300), item("Widget banana", 120)]
        let usual = DaySnapshot.UsualMeal(
            id: "usual", name: "Oats and banana", calories: 420, protein: 20, pictures: [], items: try JSONEncoder().encode(foods)
        )
        var day = DaySnapshot(day: Calendar.current.startOfDay(for: .now))
        day.usualMeals = [.lunch: [usual]]
        DaySnapshotStore.write(day, to: defaults)
        func saved() -> [MealLogModel] {
            interactor.userMeals.filter { $0.items.map(\.displayName) == ["Widget oats", "Widget banana"] }
        }

        await interactor.logUsualMeal(id: "usual", for: .lunch, in: defaults)
        await interactor.logUsualMeal(id: "usual", for: .lunch, in: defaults)

        let log = try #require(DaySnapshotStore.read(from: defaults)?.lastLog)
        #expect(await TestManagers.eventually { saved().map(\.mealId) == [log.mealId] })
        #expect(saved().first?.items.contains { $0.itemId == "Widget oats-item" } == false)

        await interactor.undoWidgetMeal(id: log.mealId, in: defaults)

        #expect(DaySnapshotStore.read(from: defaults) == day)
        #expect(await TestManagers.eventually { saved().isEmpty })
    }
}
