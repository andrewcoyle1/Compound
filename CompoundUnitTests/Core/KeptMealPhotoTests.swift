//
//  KeptMealPhotoTests.swift
//  CompoundUnitTests
//

import Testing
import UIKit
@testable import Compound

/// A meal's photo taken with no signal: kept, read later, and gone once its meal is logged.
extension AddMealPresenterTests {
    private static func scratch() -> KeptMealPhotos {
        KeptMealPhotos(userId: "user-1", root: .temporaryDirectory.appending(path: "kept-\(UUID().uuidString)"))
    }

    private var plateOfFood: UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { context in
            UIColor.brown.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
    }

    @Test("Test With No Signal The Photo Waits, With Its Meal And Its Time")
    func testPhotoIsKept() async throws {
        let store = Self.scratch()
        let screen = makeScreen(keptPhotos: store) { $0.isOffline = true }
        screen.presenter.onPhotoPicked(plateOfFood)
        await screen.presenter.onEstimatePressed()
        #expect(screen.presenter.isWaitingForSignal)
        let kept = try #require(store.all.first)
        #expect(kept.mealId == screen.presenter.mealLog.mealId)
        #expect(abs(kept.date.timeIntervalSince(screen.presenter.mealLog.date)) < 1)
        #expect(kept.image != nil)

        // One for a meal, however often it is taken.
        screen.presenter.onPhotoPicked(plateOfFood)
        await screen.presenter.onEstimatePressed()
        screen.presenter.updateMealTime(screen.presenter.mealLog.date.addingTimeInterval(-3_600))
        #expect(store.all.count == 1)
        #expect(store.all.first.map { abs($0.date.timeIntervalSince(screen.presenter.mealLog.date)) < 1 } == true)
    }

    @Test("Test It Is Read By Itself Once There Is A Signal")
    func testPhotoIsReadLater() async {
        let store = Self.scratch()
        let screen = makeScreen(keptPhotos: store) { $0.isOffline = true }
        screen.presenter.onPhotoPicked(plateOfFood)
        await screen.presenter.onEstimatePressed()
        screen.interactor.estimate = Self.estimate(of: "Toast")
        screen.interactor.isOffline = false
        await screen.presenter.readOnceOnline(every: .milliseconds(1))
        #expect(await TestManagers.eventually { screen.presenter.guesses.map(\.displayName) == ["Toast"] })
        #expect(!screen.presenter.isWaitingForSignal)
        // Kept until its foods are on the plate, where the draft holds them.
        #expect(store.all.count == 1)
        screen.presenter.onAddGuessesPressed()
        #expect(store.all.isEmpty)
    }

    @Test("Test With No Signal It Is Kept At Once, And What Is Said About It Too")
    func testNoteIsKept() async throws {
        let store = Self.scratch()
        let screen = makeScreen(keptPhotos: store) { $0.isOffline = true }
        screen.presenter.onPhotoPicked(plateOfFood)
        #expect(store.all.count == 1)
        // It can still be described.
        #expect(!screen.presenter.isWaitingForSignal)
        screen.presenter.onNoteChanged("200 g of rice")
        screen.presenter.onClosePressed()
        let kept = try #require(store.all.first)
        #expect(kept.note == "200 g of rice")

        let later = makeScreen(meal: meal(id: kept.mealId, items: []), keptPhotos: store) { $0.estimate = Self.estimate(of: "Rice") }
        await later.presenter.onKeptPhotoOpened(kept)
        #expect(later.interactor.notes == ["200 g of rice"])
        #expect(later.presenter.guesses.map(\.displayName) == ["Rice"])
        later.presenter.onAddGuessesPressed()
        #expect(store.all.isEmpty)
        #expect(kept.note.isEmpty)
    }

    @Test("Test Opened From The Day It Is Read At Once")
    func testKeptPhotoOpens() async throws {
        let store = Self.scratch()
        let logged = meal(items: [])
        try store.keep(plateOfFood, mealId: logged.mealId, date: logged.date)
        let kept = try #require(store.all.first)
        let screen = makeScreen(meal: logged, opensOn: .kept(kept), keptPhotos: store) { $0.estimate = Self.estimate(of: "Soup") }
        screen.presenter.onViewAppear()
        #expect(await TestManagers.eventually { screen.presenter.guesses.map(\.displayName) == ["Soup"] })
        screen.presenter.onLogPressed()
        #expect(await TestManagers.eventually { screen.interactor.savedMeals.count == 1 && store.all.isEmpty })
    }

    @Test("Test A Meal Logged By Hand Doesn't Leave Its Photo Behind")
    func testLoggedByHand() async {
        let store = Self.scratch()
        let screen = makeScreen(keptPhotos: store) { $0.isOffline = true }
        screen.presenter.onPhotoPicked(plateOfFood)
        await screen.presenter.onEstimatePressed()
        #expect(store.all.count == 1)
        screen.presenter.onCheckClosed()
        screen.presenter.bring([food("rye").mealItem(amount: 60)])
        screen.presenter.onLogPressed()
        #expect(await TestManagers.eventually { store.all.isEmpty })
    }

    @Test("Test Each Account Has Its Own, And A Deleted One Leaves None")
    func testAccounts() throws {
        let root = URL.temporaryDirectory.appending(path: "kept-\(UUID().uuidString)")
        let mine = KeptMealPhotos(userId: "me", root: root)
        let theirs = KeptMealPhotos(userId: "them", root: root)
        try mine.keep(plateOfFood, mealId: "early", date: Date(timeIntervalSince1970: 1_000))
        try mine.keep(plateOfFood, mealId: "late", date: Date(timeIntervalSince1970: 2_000))
        try theirs.keep(plateOfFood, mealId: "other", date: .now)
        #expect(mine.all.map(\.mealId) == ["late", "early"])

        mine.remove(mealId: "late")
        #expect(mine.all.map(\.mealId) == ["early"])
        mine.removeAll()
        #expect(mine.all.isEmpty)
        #expect(theirs.all.count == 1)
    }

    @Test("Test Nutrition Shows It, Opens It As Its Own Meal And Can Drop It")
    func testNutrition() throws {
        let root = URL.temporaryDirectory.appending(path: "kept-\(UUID().uuidString)")
        let taken = Date(timeIntervalSince1970: 1_767_000_000)
        try KeptMealPhotos(userId: "user-1", root: root).keep(plateOfFood, mealId: "lunch", date: taken)
        let router = NutritionPresenterTests.Router()
        let presenter = NutritionPresenter(interactor: NutritionPresenterTests.Interactor(), router: router, photoRoot: root)
        presenter.refreshKeptPhotos()
        let photo = try #require(presenter.keptPhotosShown.first)

        presenter.onKeptPhotoPressed(photo)
        let delegate = try #require(router.addMealDelegates.first)
        #expect(delegate.opensOn == .kept(photo))
        #expect(delegate.mealLog.mealId == "lunch")
        #expect(delegate.mealLog.dayKey == taken.dayKey)

        presenter.onKeptPhotoDeleted(photo)
        #expect(presenter.keptPhotosShown.isEmpty)
    }
}
