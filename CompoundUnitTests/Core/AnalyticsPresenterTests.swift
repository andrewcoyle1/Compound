//
//  AnalyticsPresenterTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 20/09/2026.
//

import Testing
import Foundation
@testable import Compound

/// The Progress tab, a metric's screen and Everything You Track: what they show and where they go.
@MainActor
struct AnalyticsPresenterTests {
    private typealias Logs = ProgressLogs

    private let interactor = AnalyticsInteractorDouble()
    private let router = AnalyticsRouterDouble()
    private let defaults: UserDefaults

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "progress-\(UUID().uuidString)"))
    }

    private func makeTab() -> AnalyticsPresenter {
        AnalyticsPresenter(interactor: interactor, router: router, defaults: defaults)
    }

    private func makeMetric(_ metric: ProgressMetric) -> ProgressMetricPresenter {
        ProgressMetricPresenter(interactor: interactor, router: router, delegate: ProgressMetricDelegate(metric: metric), defaults: defaults)
    }

    // MARK: - The range

    @Test("Test One Range Serves The Tab And Its Metrics, And Is Kept")
    func testRangeIsShared() {
        let tab = makeTab()
        #expect(tab.range == .threeMonths)
        let metric = makeMetric(.weight)
        metric.range = .year
        #expect(tab.range == .threeMonths)
        tab.onViewAppear(delegate: AnalyticsDelegate())
        #expect(tab.range == .year)
        #expect(makeTab().range == .year)
        // The tab only followed: the pick is counted once, where it was made.
        #expect(interactor.trackedEventNames == ["ProgressMetricView_Range_Picked"])
    }

    // MARK: - The tab

    @Test("Test A Finished Goal Is Not Followed")
    func testOnlyAnActiveGoal() {
        interactor.currentGoal = Logs.goal(.loseWeight, target: 80, status: .completed)
        #expect(makeTab().goal == nil)
        interactor.currentGoal = Logs.goal(.loseWeight, target: 80)
        #expect(makeTab().goal != nil)
    }

    @Test("Test Hiding The Weight Is Saved, And A Peek Is Not")
    func testHideWeight() async {
        let presenter = makeTab()
        presenter.onHideWeightPressed()
        #expect(await TestManagers.eventually { interactor.savedSettings.count == 1 })
        #expect(presenter.isWeightHidden)
        presenter.onPeekPressed()
        #expect(presenter.isPeeking)
        presenter.onViewDisappear(delegate: AnalyticsDelegate())
        #expect(!presenter.isPeeking)
        #expect(interactor.savedSettings.count == 1)
    }

    @Test("Test Hiding The Weight Leaves The Hidden Sections Alone")
    func testHiddenIds() {
        var settings = AnalyticsSettings(authorId: "author-1")
        settings.setVisible(false, for: .habits)
        settings.isWeightHidden = true
        #expect(!settings.isVisible(.habits))
        settings.isWeightHidden = false
        #expect(settings.hiddenSectionIds == [AnalyticsSection.habits.rawValue])
    }

    @Test("Test Each Start Opens Where It Begins", arguments: [
        (ProgressTab.Starter.weighIn, "logWeight"),
        (.food, "addMeal"),
        (.measure, "measure-all"),
        (.photo, "photos"),
        (.health, "integrations")
    ])
    func testStarters(_ starter: ProgressTab.Starter, _ screen: String) {
        makeTab().onStarterPressed(starter)
        #expect(router.shown == [screen])
    }

    @Test("Test Training Goes Back To The Workout Under Way")
    func testTrain() async {
        makeTab().onStarterPressed(.train)
        #expect(await TestManagers.eventually { router.shown == ["tracker"] })
        #expect(interactor.blankWorkouts == 1)
        interactor.activeSession = Logs.session(0, [], isFinished: false)
        makeTab().onStarterPressed(.train)
        #expect(router.shown == ["tracker", "tracker"])
        #expect(interactor.blankWorkouts == 1)
    }

    @Test("Test Starting To Log Again Ends The Break")
    func testBreak() async {
        interactor.openLoggingBreak = LoggingBreak(authorId: "author-1", startDate: Logs.date(9))
        let presenter = makeTab()
        #expect(presenter.breakSince == Logs.date(9))
        presenter.onStartLoggingAgainPressed()
        #expect(await TestManagers.eventually { interactor.openLoggingBreak == nil })
    }

    // MARK: - A metric

    @Test("Test The Strip Keeps The Metric It Was Opened On")
    func testStrip() {
        interactor.bodyMeasurements = Logs.weighIns(from: 85, to: 82) + [Logs.neck(39, 20), Logs.neck(39, 2), Logs.waist(84, 20), Logs.waist(83, 3)]
        interactor.workoutSessions = [Logs.session(9, [.init("bench", 80, 5)]), Logs.session(2, [.init("bench", 80, 5)])]
        let presenter = makeMetric(.tape(.neck))
        #expect(presenter.page.strip.map(\.metric) == [.tape(.neck), .weight, .lift("bench"), .tape(.waist)])
        presenter.onMetricPicked(.weight)
        #expect(presenter.page.series.metric == .weight)
        #expect(presenter.page.strip.map(\.metric).contains(.tape(.neck)))
    }

    @Test("Test A Hidden Weight Isn't In The Strip")
    func testHiddenWeightStrip() {
        interactor.bodyMeasurements = Logs.weighIns(from: 85, to: 82)
        interactor.stepsHistory = [Logs.steps(8_000, 1)]
        interactor.analyticsSettings.isWeightHidden = true
        #expect(makeMetric(.steps).page.strip.map(\.metric) == [.steps])
    }

    @Test("Test A Jump Overnight Says What The Line Did")
    func testJump() {
        interactor.bodyMeasurements = Logs.weighIns(from: 82.4, to: 82.4).dropLast() + [Logs.weighIn(83.9, 0)]
        #expect(makeMetric(.weight).page.note.title == "The scale said 83.9")
        interactor.bodyMeasurements = Logs.weighIns(from: 82.4, to: 82.4)
        #expect(makeMetric(.weight).page.note.title == "Level: no real change")
    }

    @Test("Test Expenditure Says How Far It Has Learned")
    func testLearning() throws {
        interactor.expenditureHistory = [Logs.estimate(2_600, 0, isLearning: true)]
        let detail = try #require(makeMetric(.expenditure).page.note.detail)
        #expect(detail.hasPrefix("12 of 21"))
        #expect(detail.contains("8 of 14"))
    }

    @Test("Test Days With No Food Are Owned Up To")
    func testMissingDays() throws {
        defaults.set(ProgressRange.fourWeeks.rawValue, forKey: "progress_range")
        interactor.userMeals = (1...19).map { Logs.meal(2_000, $0) }
        let note = makeMetric(.eaten).page.note
        #expect(try #require(note.detail).hasPrefix("9 days"))
    }

    @Test("Test Every Metric Opens Its Entries", arguments: [
        (ProgressMetric.weight, "scaleWeight"),
        (.lift("bench"), "exerciseDetail"),
        (.tape(.waist), "measurement-waist"),
        (.bodyFat, "visualBodyFat"),
        (.expenditure, "expenditure"),
        (.eaten, "nutritionMetric-macros"),
        (.protein, "nutritionMetric-protein"),
        (.steps, "steps")
    ])
    func testEntries(_ metric: ProgressMetric, _ screen: String) {
        let presenter = makeMetric(metric)
        presenter.onEveryEntryPressed(presenter.page.series)
        #expect(router.shown == [screen])
    }

    @Test("Test Steps Open Their Goal, And A Tape Measures Again")
    func testActions() {
        let presenter = makeMetric(.steps)
        presenter.action(for: presenter.page.series)?.perform()
        let waist = makeMetric(.tape(.waist))
        waist.action(for: waist.page.series)?.perform()
        #expect(router.shown == ["steps", "measure-waist"])
    }

    // MARK: - Two beside each other

    @Test("Test A Figure Is Put Beside Another With A Line")
    func testCompare() {
        let days = [20, 10, 2]
        interactor.bodyMeasurements = days.map { day in
            BodyMeasurementEntry(authorId: "author-1", weightKg: 82, waistCircumference: 84, date: Date().addingTimeInterval(Double(-day) * 86_400))
        }
        let presenter = ProgressComparePresenter(interactor: interactor, delegate: ProgressCompareDelegate(first: .weight), defaults: compareDefaults)
        #expect(presenter.page.others.map(\.metric) == [.tape(.waist)])
        #expect(presenter.page.second?.metric == .tape(.waist))
    }

    @Test("Test A Hidden Weight Is Not Offered")
    func testCompareHidden() {
        interactor.bodyMeasurements = [20, 2].map { day in
            BodyMeasurementEntry(authorId: "author-1", weightKg: 82, waistCircumference: 84, date: Date().addingTimeInterval(Double(-day) * 86_400))
        }
        interactor.analyticsSettings.isWeightHidden = true
        let presenter = ProgressComparePresenter(interactor: interactor, delegate: ProgressCompareDelegate(first: .tape(.waist)), defaults: compareDefaults)
        #expect(presenter.page.others.isEmpty)
        #expect(presenter.page.second == nil)
    }

    private var compareDefaults: UserDefaults { UserDefaults(suiteName: "compare-\(UUID().uuidString)") ?? .standard }

    // MARK: - Everything You Track

    @Test("Test Everything Is Listed Once, And Found By Name")
    func testLibrary() {
        interactor.bodyMeasurements = Logs.weighIns(from: 85, to: 82) + [Logs.neck(39, 20), Logs.waist(84, 20)]
        interactor.workoutSessions = [Logs.session(9, [.init("bench", 80, 5), .init("row", 60, 5)])]
        let presenter = ProgressLibraryPresenter(interactor: interactor, router: router, defaults: defaults)
        #expect(presenter.contents.onTab.map(\.metric) == [.weight, .lift("bench"), .tape(.waist)])
        #expect(presenter.contents.rest.map(\.metric) == [.tape(.neck), .lift("row")])
        presenter.search = "row"
        #expect(presenter.contents.onTab.isEmpty)
        #expect(presenter.contents.rest.map(\.metric) == [.lift("row")])
        presenter.search = "zzz"
        #expect(presenter.contents.isEmpty)
    }

    @Test("Test A New Log Shows In What Was Already Open")
    func testNewLogsShow() {
        interactor.bodyMeasurements = Logs.weighIns(from: 85, to: 82)
        let library = ProgressLibraryPresenter(interactor: interactor, router: router, defaults: defaults)
        let tab = AnalyticsPresenter(interactor: interactor, router: router, defaults: defaults)
        #expect(library.contents.rest.isEmpty)
        #expect(tab.tab.big.isEmpty)
        interactor.workoutSessions = [Logs.session(9, [.init("bench", 80, 5)])]
        #expect(library.contents.onTab.map(\.metric) == [.weight, .lift("bench")])
        #expect(tab.tab.big.map(\.metric) == [.lift("bench")])
        interactor.analyticsSettings.setVisible(false, for: .exercises)
        #expect(library.contents.rest.map(\.metric) == [.lift("bench")])
        #expect(tab.tab.big.isEmpty)
    }

    @Test("Test A Hidden Weight Has No Figure In The List")
    func testLibraryHidesWeight() {
        interactor.bodyMeasurements = Logs.weighIns(from: 85, to: 82)
        interactor.analyticsSettings.isWeightHidden = true
        let presenter = ProgressLibraryPresenter(interactor: interactor, router: router, defaults: defaults)
        #expect(presenter.contents.onTab.map(presenter.value) == [""])
    }

    @Test("Test Every Overview Opens A Screen Of Its Own")
    func testOverviews() {
        let presenter = ProgressLibraryPresenter(interactor: interactor, router: router, defaults: defaults)
        ProgressLibraryPresenter.Overview.allCases.forEach(presenter.onOverviewPressed)
        #expect(Set(router.shown).count == ProgressLibraryPresenter.Overview.allCases.count)
    }
}
