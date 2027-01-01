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

    @Test("Test A Lift And A Tape Say Whether They Moved", arguments: [(80.0, true), (100.0, false)])
    func testJudgedNotes(_ first: Double, _ isMoved: Bool) {
        interactor.workoutSessions = Logs.weekly("bench", [first, first, first, 100, 100, 100])
        interactor.bodyMeasurements = [Logs.waist(isMoved ? 90 : 84.5, 30), Logs.waist(84, 2)]
        for metric in [ProgressMetric.lift("bench"), .tape(.waist)] {
            let note = makeMetric(metric).page.note
            #expect((note.title == "Level: no real change") == !isMoved)
            #expect(note.method?.id == MethodInfo.realChange.id)
        }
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

    private func makeLibrary() -> ProgressLibraryPresenter {
        ProgressLibraryPresenter(interactor: interactor, router: router, defaults: defaults)
    }

    private func subjects(_ presenter: ProgressLibraryPresenter, _ group: ProgressLibrary.Group) -> [ProgressRow.Subject] {
        presenter.rows(presenter.library.section(group)).map(\.subject)
    }

    @Test("Test Everything Is Listed Once, In Its Group, And Pinned Where The Tab Has It")
    func testLibrary() {
        interactor.bodyMeasurements = Logs.weighIns(from: 85, to: 82) + [Logs.neck(39, 20), Logs.waist(84, 20)]
        interactor.workoutSessions = [Logs.session(9, [.init("bench", 80, 5), .init("row", 60, 5)])]
        let presenter = makeLibrary()
        #expect(subjects(presenter, .body) == [.metric(.weight), .metric(.tape(.neck)), .metric(.tape(.waist))])
        #expect(subjects(presenter, .training) == [.metric(.lift("bench")), .metric(.lift("row"))])
        let pinned = presenter.library.sections.flatMap(\.rows).filter(\.isOnTab).map(\.subject)
        #expect(Set(pinned) == [.metric(.weight), .metric(.tape(.waist)), .metric(.lift("bench"))])
    }

    @Test("Test The Search Finds Figures And The Screens That Show Several")
    func testLibrarySearch() {
        interactor.bodyMeasurements = Logs.weighIns(from: 85, to: 82)
        interactor.workoutSessions = [Logs.session(9, [.init("row", 60, 5)]), Logs.session(300, [.init("bench", 60, 5)])]
        let presenter = makeLibrary()
        presenter.search = " "
        #expect(!presenter.isSearching)
        presenter.search = "bench"
        // One from before the range is found too.
        #expect(presenter.found.flatMap(\.rows).map(\.subject) == [.metric(.lift("bench"))])
        presenter.search = "photo"
        #expect(presenter.found.flatMap(\.overviews) == [.photos])
        presenter.search = "zzz"
        #expect(presenter.found.isEmpty)
    }

    @Test("Test A New Log Shows In What Was Already Open")
    func testNewLogsShow() {
        interactor.bodyMeasurements = Logs.weighIns(from: 85, to: 82)
        let library = makeLibrary()
        let tab = AnalyticsPresenter(interactor: interactor, router: router, defaults: defaults)
        #expect(subjects(library, .training).isEmpty)
        #expect(tab.tab.big.isEmpty)
        interactor.workoutSessions = [Logs.session(9, [.init("bench", 80, 5)])]
        #expect(library.library.section(.training).rows.map(\.isOnTab) == [true])
        #expect(tab.tab.big.map(\.metric) == [.lift("bench")])
        interactor.analyticsSettings.setVisible(false, for: .exercises)
        #expect(library.library.section(.training).rows.map(\.isOnTab) == [false])
        #expect(tab.tab.big.isEmpty)
    }

    @Test("Test The Library Shares The Range")
    func testLibraryRange() {
        let presenter = makeLibrary()
        presenter.range = .year
        #expect(makeTab().range == .year)
        #expect(interactor.trackedEventNames == ["ProgressLibraryView_Range_Picked"])
    }

    @Test("Test Only A Hidden Weight Is Hidden")
    func testLibraryHidesWeight() {
        interactor.bodyMeasurements = Logs.weighIns(from: 85, to: 82) + [Logs.waist(84, 20)]
        interactor.analyticsSettings.isWeightHidden = true
        let presenter = makeLibrary()
        #expect(presenter.library.section(.body).rows.map(presenter.isHidden) == [true, false])
    }

    @Test("Test Four Lifts Show Until The Rest Are Asked For")
    func testMoreLifts() {
        interactor.workoutSessions = [Logs.session(9, ["a", "b", "c", "d", "e", "f"].map { .init($0, 60, 5) })]
        let presenter = makeLibrary()
        #expect(subjects(presenter, .training).count == 4)
        #expect(presenter.more(presenter.library.section(.training)) == 2)
        presenter.onMorePressed(.training)
        #expect(subjects(presenter, .training).count == 6)
        #expect(presenter.more(presenter.library.section(.training)) == 2)
        presenter.onMorePressed(.training)
        #expect(subjects(presenter, .training).count == 4)
    }

    @Test("Test Only Measurements That Held Are Put Away")
    func testMoreMeasurements() throws {
        // One tape of each, all level but the neck and the left calf.
        func entry(_ daysAgo: Int, moved: Double) -> BodyMeasurementEntry {
            BodyMeasurementEntry(
                authorId: "author-1", weightKg: 82, neckCircumference: 39 + moved, shoulderCircumference: 120, chestCircumference: 100,
                waistCircumference: 84, hipCircumference: 98, leftCalfCircumference: 38 + moved, rightCalfCircumference: 38,
                date: Date().addingTimeInterval(Double(-daysAgo) * 86_400)
            )
        }
        interactor.bodyMeasurements = [entry(20, moved: 0), entry(2, moved: 4)]
        let presenter = makeLibrary()
        let section = presenter.library.section(.body)
        #expect(section.rows.count == 8)
        let shown = presenter.rows(section)
        #expect(presenter.more(section) == section.rows.count - shown.count)
        #expect(presenter.more(section) > 0)
        #expect(shown.contains { $0.subject == .metric(.weight) })
        let away = section.rows.filter { !shown.contains($0) }
        #expect(away.allSatisfy { !$0.hasMoved && !$0.isOnTab })
        presenter.onMorePressed(.body)
        #expect(presenter.rows(section) == section.rows)
        // The lifts are opened on their own.
        #expect(presenter.opened == [.body])
    }

    @Test("Test Every Overview Is In One Group And Opens A Screen Of Its Own")
    func testOverviews() {
        let presenter = makeLibrary()
        let grouped = ProgressLibrary.Group.allCases.flatMap { [$0.main] + $0.others }
        #expect(grouped.count == ProgressOverview.allCases.count)
        #expect(Set(grouped) == Set(ProgressOverview.allCases))
        grouped.forEach(presenter.onOverviewPressed)
        #expect(Set(router.shown).count == ProgressOverview.allCases.count)
    }

    @Test("Test An Empty Group Starts Where It Begins")
    func testLibraryStarters() {
        let presenter = makeLibrary()
        ProgressLibrary.Group.allCases.compactMap(\.starter).forEach(presenter.onStarterPressed)
        #expect(router.shown == ["logWeight", "workouts", "addMeal"])
    }
}
