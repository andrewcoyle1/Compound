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

    @Test("Test The Tape Is Judged By How Far Off It Is In Each Place")
    func testTape() {
        var reader = Logs.reader()
        reader.measurements = [Logs.waist(86.5, 60), Logs.waist(84, 2), Logs.neck(39, 50), Logs.neck(39, 20), Logs.neck(39, 1)]
        let waist = reader.tape(.waist)
        #expect(waist.change == -2.5)
        #expect(waist.start == 86.5)
        #expect(waist.verdict == .moved)
        #expect(!waist.isClear)
        #expect(reader.tape(.neck).verdict == .level)
        // The waist goes first, though the neck was measured more.
        #expect(reader.tapes == [.waist, .neck])
    }

    @Test("Test The Bust And Body Fat Have Nothing To Be Judged By")
    func testUnjudged() {
        var reader = Logs.reader()
        reader.measurements = [(40, 95.0), (2, 88.0)].map { daysAgo, value in
            BodyMeasurementEntry(id: "\(daysAgo)", authorId: "author-1", bodyFatPercentage: value / 4, bustCircumference: value, date: Logs.date(daysAgo))
        }
        for series in [reader.tape(.bust), reader.bodyFat] {
            #expect(series.verdict == .unjudged)
            #expect(series.change != nil)
        }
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

    @Test("Test A Lift Is Its Last Three Workouts Against Its First Three")
    func testLiftChange() throws {
        var reader = Logs.reader()
        reader.sessions = Logs.weekly("bench", [80, 80, 80, 85, 85, 85], reps: 6)
        let series = reader.lift("bench")
        #expect(series.unit == .load(templateId: "bench"))
        #expect(abs(try #require(series.change) - 6) < 0.001)
        #expect(series.verdict == .moved)
        #expect(!series.isClear)
        // One bad day at the end isn't a change.
        reader.sessions = Logs.weekly("bench", [80, 80, 80, 80, 80, 74], reps: 6)
        #expect(reader.lift("bench").verdict == .level)
    }

    @Test("Test A Lift Waits For Six Workouts")
    func testFewWorkouts() {
        var reader = Logs.reader()
        reader.sessions = Logs.weekly("bench", [80, 90])
        let series = reader.lift("bench")
        #expect(series.verdict == .needs(4))
        #expect(series.change == nil)
        #expect(series.figure != nil)
    }

    @Test("Test A Lift With No Weight Counts Its Reps")
    func testReps() {
        var reader = Logs.reader()
        reader.sessions = [8, 8, 8, 11, 11, 11].enumerated().map { place, reps in Logs.session(40 - 7 * place, [.init("dip", nil, reps)]) }
        let series = reader.lift("dip")
        #expect(series.unit == .reps)
        #expect(series.figure == 11)
        #expect(series.change == 3)
        #expect(series.verdict == .moved)
    }

    @Test("Test A Lift Whose Sets Are Too Long For A Max Stays And Says So")
    func testTooLongForAMax() throws {
        var reader = Logs.reader()
        reader.sessions = Logs.weekly("bench", [60, 60, 60], reps: 12)
        let never = try #require(reader.lifts.first)
        #expect(never.lacksMax)
        #expect(never.figure == nil)
        #expect(never.unit == .load(templateId: "bench"))
        #expect(ProgressPlateText(never, figures: ProgressFigures(), isBig: true).detail == ProgressSeries.lacksMaxText)
        let row = try #require(ProgressRow(never, figures: ProgressFigures(), isOnTab: false))
        #expect(row.change == .lacksMax)
        #expect(row.lastLogged == nil)
        #expect(row.waitingText == ProgressSeries.lacksMaxText)
        #expect(row.standingText(ProgressFigures()) == Format.placeholder)
    }

    @Test("Test Only The Latest Workout Says A Lift's Sets Are Too Long")
    func testLatestTooLong() {
        var reader = Logs.reader()
        reader.sessions = [Logs.session(20, [.init("bench", 80, 8)]), Logs.session(10, [.init("bench", 80, 12)])]
        #expect(reader.lift("bench").lacksMax)
        #expect(reader.lift("bench").figure != nil)
        #expect(reader.lift("bench").latest == Logs.date(10))
        reader.sessions.append(Logs.session(5, [.init("bench", 85, 8)]))
        #expect(!reader.lift("bench").lacksMax)
        #expect(reader.lift("bench").verdict == .needs(4))
    }

    @Test("Test A Lift Too Long For A Max Before The Range Isn't In It")
    func testTooLongBeforeTheRange() {
        var reader = Logs.reader(.fourWeeks)
        reader.sessions = [Logs.session(60, [.init("bench", 60, 12)])]
        #expect(reader.lifts.isEmpty)
        #expect(!reader.lift("bench").lacksMax)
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

    @Test("Test Steps Are Compared By Four Whole Weeks On Each Side")
    func testMeanChange() {
        var reader = Logs.reader(.fourWeeks)
        reader.steps = (1...28).map { Logs.steps(8_000, $0) }
        #expect(reader.series(.steps).change == nil)
        reader.steps += (29...40).map { Logs.steps(7_000, $0) }
        #expect(reader.series(.steps).change == nil)
        #expect(reader.series(.steps).verdict == .unjudged)
        reader.steps += (41...56).map { Logs.steps(7_000, $0) }
        #expect(reader.series(.steps).change == 1_000)
        #expect(reader.series(.steps).verdict == .moved)
        #expect(reader.series(.steps).weeks == 4)
    }

    @Test("Test Steps That Differ As Much Week By Week Are Level")
    func testLevelSteps() {
        var reader = Logs.reader(.fourWeeks)
        // The same swing in every four weeks, and 300 more in the latest.
        reader.steps = (1...56).map { day in Logs.steps([7_000, 9_000, 8_000, 6_000][(day - 1) / 7 % 4] + (day > 28 ? 0 : 300), day) }
        #expect(reader.series(.steps).change == 300)
        #expect(reader.series(.steps).verdict == .level)
    }

    @Test("Test Eaten Is Compared And Not Judged")
    func testEatenChange() {
        var reader = Logs.reader(.fourWeeks)
        reader.meals = (1...28).map { Logs.meal(2_000, $0) } + (29...40).map { Logs.meal(1_800, $0) }
        #expect(reader.series(.eaten).change == 200)
        #expect(reader.series(.eaten).verdict == .unjudged)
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

/// A rule's cases that end in a change with its verdict, or in none.
private struct JudgedCase<Input: Decodable>: Decodable {
    let input: Input
    let expected: JudgedExpected?
}

private struct JudgedExpected: Decodable {
    let start: Double
    let change: Double
    let moved: Bool
    let isClear: Bool
}

private struct BestsInput: Decodable {
    let bests: [Double]
}

private struct TapeInput: Decodable {
    let site: TapeSite
    let readings: [Double]
}

private struct StepsInput: Decodable {
    let before: [[Double]]
    let now: [[Double]]
}

private struct ProgressFixture: Decodable {
    let realChange: [RealChangeCase]
    let realWeightChange: [RealWeightCase]
    let liftChange: [JudgedCase<BestsInput>]
    let repsChange: [JudgedCase<BestsInput>]
    let tapeChange: [JudgedCase<TapeInput>]
    let stepsChange: [JudgedCase<StepsInput>]
}

/// `RealChange` against the same cases as `maths/`.
struct ProgressParityTests {
    private func fixture() throws -> ProgressFixture {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("contracts/fixtures/progress-parity.json")
        return try JSONDecoder().decode(ProgressFixture.self, from: Data(contentsOf: url))
    }

    private func check<Input>(_ cases: [JudgedCase<Input>], _ judge: (Input) -> RealChange.Judged?) {
        #expect(cases.count > 5)
        for item in cases {
            let actual = judge(item.input)
            guard let actual, let expected = item.expected else {
                #expect(actual == nil && item.expected == nil, "\(item.input)")
                continue
            }
            #expect(abs(actual.start - expected.start) < 1e-6, "\(item.input)")
            #expect(abs(actual.change - expected.change) < 1e-6, "\(item.input)")
            #expect(actual.moved == expected.moved, "\(item.input)")
            #expect(actual.isClear == expected.isClear, "\(item.input)")
        }
    }

    @Test("Test Lifts, Tape And Steps Match The Parity Fixture")
    func testJudged() throws {
        let fixture = try fixture()
        check(fixture.liftChange) { RealChange.lift($0.bests) }
        check(fixture.repsChange) { RealChange.reps($0.bests) }
        check(fixture.tapeChange) { RealChange.tape($0.readings, at: $0.site) }
        check(fixture.stepsChange) { RealChange.steps(before: $0.before, now: $0.now) }
    }

    @Test("Test A Real Change Matches The Parity Fixture")
    func testFixture() throws {
        let fixture = try fixture()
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
