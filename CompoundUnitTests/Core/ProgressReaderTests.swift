//
//  ProgressReaderTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// What Progress reads out of the logs: a missing day is never a zero, and a wobble is never a change.
struct ProgressReaderTests {
    private typealias Logs = ProgressLogs

    // MARK: - Weight

    @Test("Test A Weight That Came Down Has Moved")
    func testMovedWeight() throws {
        var reader = Logs.reader()
        reader.measurements = Logs.weighIns(from: 85.5, to: 82.4)
        let series = reader.weight
        #expect(series.verdict == .moved)
        #expect(abs(try #require(series.change) + 3.1) < 0.3)
        #expect(series.readings.count == 41)
    }

    @Test("Test A Wobble Is Level")
    func testLevelWeight() {
        var reader = Logs.reader()
        reader.measurements = Logs.weighIns(from: 82.6, to: 82.4)
        #expect(reader.weight.verdict == .level)
    }

    @Test("Test One Weigh-In Is A Figure And No Change")
    func testOneWeighIn() {
        var reader = Logs.reader()
        reader.measurements = [Logs.weighIn(82, 3), Logs.weighIn(70, 2, isDeleted: true)]
        #expect(reader.weight.figure == 82)
        #expect(reader.weight.change == nil)
        #expect(reader.weight.verdict == .needs(1))
    }

    @Test("Test A Weigh-In From Before The Range Still Says Where It Stands")
    func testOldWeighIn() {
        var reader = Logs.reader(.fourWeeks)
        reader.measurements = [Logs.weighIn(82, 60)]
        #expect(reader.weight.figure == 82)
        #expect(reader.weight.points.isEmpty)
        #expect(reader.weight.verdict == .needs(2))
    }

    @Test("Test A Month With No Weigh-In Is A Gap")
    func testGap() throws {
        var reader = Logs.reader()
        reader.measurements = [Logs.weighIn(83, 60), Logs.weighIn(83, 40), Logs.weighIn(83.1, 0)]
        let gap = try #require(reader.weight.gap)
        #expect(gap.lowerBound == Logs.date(40))
        #expect(gap.upperBound == Logs.date(0))
        reader.measurements = Logs.weighIns(from: 83, to: 83)
        #expect(reader.weight.gap == nil)
    }

    // MARK: - Tape

    @Test("Test The Tape Shows Its Change And Judges Nothing")
    func testTape() {
        var reader = Logs.reader()
        reader.measurements = [Logs.waist(86.5, 60), Logs.waist(84, 2), Logs.neck(39, 50), Logs.neck(39, 20), Logs.neck(39, 1)]
        let waist = reader.tape(.waist)
        #expect(waist.change == -2.5)
        #expect(waist.verdict == .unjudged)
        // The waist goes first, though the neck was measured more.
        #expect(reader.tapes == [.waist, .neck])
    }

    // MARK: - Lifts

    @Test("Test Lifts Go By How Often They Were Trained")
    func testLiftOrder() {
        var reader = Logs.reader()
        reader.sessions = [
            Logs.session(30, [.init("bench", 80, 5), .init("squat", 120, 5)]),
            Logs.session(20, [.init("bench", 82.5, 5)]),
            Logs.session(10, [.init("bench", 85, 5), .init("squat", 125, 5)]),
            Logs.session(5, [.init("squat", 200, 5)], isFinished: false),
            Logs.session(4, [.init("squat", 200, 5)], isDeleted: true)
        ]
        #expect(reader.lifts.map(\.metric) == [.lift("bench"), .lift("squat")])
        #expect(reader.lifts.map(\.points.count) == [3, 2])
        #expect(reader.lift("bench").name == "Bench")
    }

    @Test("Test A Lift Is Its Estimated One-Rep Max, Unjudged")
    func testLiftChange() throws {
        var reader = Logs.reader()
        reader.sessions = [Logs.session(30, [.init("bench", 80, 6)]), Logs.session(3, [.init("bench", 85, 6)])]
        let series = reader.lift("bench")
        #expect(series.unit == .load(templateId: "bench"))
        #expect(abs(try #require(series.change) - 6) < 0.001)
        #expect(series.verdict == .unjudged)
    }

    @Test("Test A Lift With No Weight Counts Its Reps")
    func testReps() {
        var reader = Logs.reader()
        reader.sessions = [Logs.session(30, [.init("dip", nil, 8)]), Logs.session(3, [.init("dip", nil, 11)])]
        let series = reader.lift("dip")
        #expect(series.unit == .reps)
        #expect(series.figure == 11)
        #expect(series.change == 3)
    }

    // MARK: - Expenditure

    @Test("Test Expenditure Is Judged By How Sure It Is")
    func testExpenditure() {
        var reader = Logs.reader()
        reader.expenditure = [Logs.estimate(2_640, 40), Logs.estimate(2_600, 0)]
        #expect(reader.series(.expenditure).verdict == .level)
        reader.expenditure = [Logs.estimate(2_840, 40), Logs.estimate(2_600, 0)]
        #expect(reader.series(.expenditure).verdict == .moved)
        #expect(reader.series(.expenditure).band.count == 2)
    }

    @Test("Test The Profile's Estimate Isn't Drawn As Learned")
    func testLearning() {
        var reader = Logs.reader()
        reader.expenditure = [Logs.estimate(2_640, 40, isLearning: true), Logs.estimate(2_600, 0, isLearning: true)]
        #expect(reader.series(.expenditure).isEmpty)
    }

    // MARK: - Daily means

    @Test("Test A Day With Nothing Logged Is Left Out And Not Zero")
    func testMeanLeavesDaysOut() {
        var reader = Logs.reader(.fourWeeks)
        reader.meals = [Logs.meal(2_000, 3), Logs.meal(2_200, 2), Logs.meal(0, 5)]
        let series = reader.series(.eaten)
        #expect(series.figure == 2_100)
        #expect(series.days == 2)
    }

    @Test("Test Today Is Left Out Until It Is Over")
    func testMeanLeavesTodayOut() {
        var reader = Logs.reader(.fourWeeks)
        reader.meals = [Logs.meal(2_000, 1), Logs.meal(300, 0)]
        #expect(reader.series(.eaten).figure == 2_000)
    }

    @Test("Test A Mean Is Compared Only With Enough Days Before It")
    func testMeanChange() {
        var reader = Logs.reader(.fourWeeks)
        reader.steps = (1...28).map { Logs.steps(8_000, $0) }
        #expect(reader.series(.steps).change == nil)
        reader.steps += (29...40).map { Logs.steps(7_000, $0) }
        #expect(reader.series(.steps).change == 1_000)
    }

    @Test("Test Two Counts For One Day Keep The Higher")
    func testStepsOncePerDay() {
        var reader = Logs.reader(.fourWeeks)
        reader.steps = [Logs.steps(8_000, 1), Logs.steps(3_000, 1, id: "-watch")]
        #expect(reader.series(.steps).figure == 8_000)
    }

    @Test("Test A Longer Range Draws Weeks")
    func testWeeks() {
        var reader = Logs.reader(.threeMonths)
        reader.steps = (1...91).map { Logs.steps(8_000, $0) }
        let series = reader.series(.steps)
        #expect(series.pointDays == 7)
        #expect(series.points.count == 13)
        #expect(series.points.allSatisfy { $0.value == 8_000 })
        #expect(series.days == 91)
    }

    @Test("Test Protein Leaves Out A Day That Doesn't Say")
    func testProtein() {
        var reader = Logs.reader(.fourWeeks)
        reader.meals = [Logs.meal(2_000, 3, protein: 150), Logs.meal(2_200, 2)]
        #expect(reader.series(.protein).figure == 150)
    }
}

private struct RealChangeCase: Decodable {
    let input: RealChangeInput
    let expected: Bool
}

private struct RealChangeInput: Decodable {
    let change: Double
    let firstSD: Double
    let lastSD: Double
}

private struct RealWeightCase: Decodable {
    let input: RealWeightInput
    let expected: Bool
}

private struct RealWeightInput: Decodable {
    let firstKg: Double
    let lastKg: Double
}

private struct ProgressFixture: Decodable {
    let realChange: [RealChangeCase]
    let realWeightChange: [RealWeightCase]
}

/// `RealChange` against the same cases as `maths/`.
struct ProgressParityTests {
    @Test("Test A Real Change Matches The Parity Fixture")
    func testFixture() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("contracts/fixtures/progress-parity.json")
        let fixture = try JSONDecoder().decode(ProgressFixture.self, from: Data(contentsOf: url))
        #expect(fixture.realChange.count > 4)
        for item in fixture.realChange {
            let actual = RealChange.isReal(change: item.input.change, firstSD: item.input.firstSD, lastSD: item.input.lastSD)
            #expect(actual == item.expected, "\(item.input)")
        }
        #expect(fixture.realWeightChange.count > 4)
        for item in fixture.realWeightChange {
            #expect(RealChange.isRealWeight(firstKg: item.input.firstKg, lastKg: item.input.lastKg) == item.expected, "\(item.input)")
        }
    }
}
