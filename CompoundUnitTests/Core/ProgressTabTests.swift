//
//  ProgressTabTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// What the tab puts at the top, and which plates it finds room for.
struct ProgressTabTests {
    private typealias Logs = ProgressLogs

    private func state(_ tab: ProgressTab) -> ProgressTab.WeightState? {
        if case .weight(_, let state) = tab.lead { return state }
        return nil
    }

    private func isReached(_ tab: ProgressTab) -> Bool {
        if case .reached = tab.lead { return true }
        return false
    }

    // MARK: - The top

    @Test("Test Losing Toward The Goal Is Plain, And Gaining Against It Is Not")
    func testWrongWay() {
        var reader = Logs.reader()
        let goal = Logs.goal(.loseWeight, target: 80)
        reader.measurements = Logs.weighIns(from: 85.5, to: 82.4)
        #expect(state(ProgressTab(reader: reader, goal: goal)) == .plain)
        reader.measurements = Logs.weighIns(from: 82.4, to: 85.5)
        #expect(state(ProgressTab(reader: reader, goal: goal)) == .wrongWay)
        #expect(state(ProgressTab(reader: reader, goal: Logs.goal(.gainWeight, target: 90))) == .plain)
        #expect(state(ProgressTab(reader: reader, goal: nil)) == .plain)
    }

    @Test("Test A Wobble Against The Goal Is No Warning")
    func testWobbleIsNoWarning() {
        var reader = Logs.reader()
        reader.measurements = Logs.weighIns(from: 82.4, to: 82.6)
        #expect(state(ProgressTab(reader: reader, goal: Logs.goal(.loseWeight, target: 80))) == .plain)
    }

    @Test("Test The Goal Is Reached From Its Own Side")
    func testReached() {
        var reader = Logs.reader()
        reader.measurements = Logs.weighIns(from: 85.5, to: 82.4)
        #expect(isReached(ProgressTab(reader: reader, goal: Logs.goal(.loseWeight, target: 83))))
        #expect(!isReached(ProgressTab(reader: reader, goal: Logs.goal(.gainWeight, target: 90))))
        #expect(!isReached(ProgressTab(reader: reader, goal: Logs.goal(.maintain, target: 83, rate: 0))))
    }

    @Test("Test Holding A Weight Says When The Trend Has Left Its Range")
    func testDrift() throws {
        var reader = Logs.reader()
        reader.measurements = Logs.weighIns(from: 85.5, to: 82.4)
        let drift = try #require(ProgressTab(reader: reader, goal: Logs.goal(.maintain, target: 80, rate: 0)).driftKg)
        #expect(drift > 0.8)
        let near = reader.weight.points.last?.value ?? 0
        #expect(ProgressTab(reader: reader, goal: Logs.goal(.maintain, target: near + 0.3, rate: 0)).driftKg == nil)
        #expect(ProgressTab(reader: reader, goal: Logs.goal(.loseWeight, target: 80)).driftKg == nil)
    }

    @Test("Test The First Weigh-In After A Month Says So")
    func testBack() {
        var reader = Logs.reader()
        reader.measurements = [Logs.weighIn(83.4, 60), Logs.weighIn(83, 34), Logs.weighIn(83.1, 0)]
        #expect(state(ProgressTab(reader: reader, goal: nil)) == .back)
        reader.measurements += [Logs.weighIn(83, 1)]
        #expect(state(ProgressTab(reader: reader, goal: nil)) == .plain)
    }

    @Test("Test Someone Who Never Weighs In Sees Their Lifts")
    func testLiftsLead() throws {
        var reader = Logs.reader()
        reader.sessions = Logs.weekly("bench", [80, 80, 80, 90, 90, 90]) + Logs.weekly("row", [70, 70, 70, 60, 60, 60])
            + Logs.weekly("squat", [100, 100, 100, 101, 101, 101]) + Logs.weekly("curl", [30, 40])
        let tab = ProgressTab(reader: reader, goal: nil)
        guard case .lifts(let risen, let compared) = tab.lead else {
            Issue.record("The lifts should lead")
            return
        }
        // The squat's rise is a wobble, and the curl was done too few times to compare.
        #expect(risen == 1)
        #expect(compared == 3)
    }

    @Test("Test The First Day Offers Every Start")
    func testFirstDay() {
        let tab = ProgressTab(reader: Logs.reader(), goal: nil)
        guard case .nothing = tab.lead else {
            Issue.record("There is nothing to compare")
            return
        }
        #expect(tab.starters == ProgressTab.Starter.allCases)
        #expect(tab.big.isEmpty && tab.small.isEmpty)
    }

    // MARK: - The plates

    @Test("Test The Most Trained Lift And The Waist Get The Lines")
    func testBigPlates() {
        var reader = Logs.reader()
        reader.measurements = [Logs.waist(86, 40), Logs.waist(84, 2)]
        reader.sessions = [Logs.session(30, [.init("bench", 80, 5), .init("row", 70, 5)]), Logs.session(3, [.init("bench", 85, 5)])]
        #expect(ProgressTab(reader: reader, goal: nil).big.map(\.metric) == [.lift("bench"), .tape(.waist)])
        reader.measurements = []
        let tab = ProgressTab(reader: reader, goal: nil)
        #expect(tab.big.map(\.metric) == [.lift("bench"), .lift("row")])
        #expect(tab.starters.isEmpty)
    }

    @Test("Test A Section Turned Off Keeps Its Plates Off")
    func testHidden() {
        var reader = Logs.reader()
        reader.steps = (1...20).map { Logs.steps(8_000, $0) }
        reader.meals = (1...20).map { Logs.meal(2_000, $0, protein: 150) }
        #expect(ProgressTab(reader: reader, goal: nil).small.map(\.metric) == [.steps, .eaten, .protein])
        var settings = AnalyticsSettings(authorId: "author-1")
        settings.setVisible(false, for: .nutrition)
        #expect(ProgressTab(reader: reader, goal: nil) { settings.hides($0) }.small.map(\.metric) == [.steps])
    }

    // MARK: - The goal's date

    @Test("Test The Goal's Date Is Its Distance At Its Rate")
    func testGoalDate() {
        let now = Date()
        let date = ProgressTab.goalDate(Logs.goal(.loseWeight, target: 80), trendKg: 82, now: now, calendar: .current)
        #expect(date == Calendar.current.date(byAdding: .day, value: 28, to: now))
        #expect(ProgressTab.goalDate(Logs.goal(.loseWeight, target: 80), trendKg: 79, now: now, calendar: .current) == nil)
        #expect(ProgressTab.goalDate(Logs.goal(.maintain, target: 80, rate: 0), trendKg: 82, now: now, calendar: .current) == nil)
    }

    // MARK: - In words

    @Test("Test Figures Are In The Person's Own Units")
    func testFigures() {
        let figures = ProgressFigures(weightUnit: .pounds, lengthUnit: .inches, loadUnit: { _ in .kilograms })
        #expect(figures.figure(100, .bodyWeight) == 220.5.formatted())
        #expect(figures.figure(100, .load(templateId: "bench")) == "100")
        #expect(figures.figure(2.54, .length) == "1")
        #expect(figures.label(.length) == "in")
    }

    @Test("Test A Change Too Small To Write Has No Sign")
    func testSmallChange() {
        let figures = ProgressFigures()
        #expect(figures.change(-0.01, .bodyWeight) == "0")
        #expect(figures.change(0.4, .kcal) == "0")
        #expect(figures.change(9, .load(templateId: "bench")) == "+9")
        #expect(figures.change(-3.1, .bodyWeight).hasSuffix(3.1.formatted()))
    }
}
