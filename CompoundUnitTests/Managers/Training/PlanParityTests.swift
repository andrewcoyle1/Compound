//
//  PlanParityTests.swift
//  CompoundUnitTests
//
//  Holds the Swift copy of the training plan to contracts/fixtures/plan-parity.json, which `npm run plan-parity` in maths/
//  writes from the TypeScript. When the two differ the Swift is wrong: never write the fixture again to make this pass.
//

import Foundation
import Testing
@testable import Compound

struct PlanParityTests {

    private struct Fixture: Decodable {
        let generator: Int
        let constants: PlanConstants
        let settings: [SettingsCase]
        let zoneTargets: [ZoneCase]
        let ftp: [FTPCase]
        let thresholdPaces: [PaceCase]
        let seasons: [SeasonCase]
    }

    private struct SettingsCase: Decodable {
        let profile: PlanProfile
        let changes: [String: Double]
        let expected: PlanSettings
    }

    private struct ZoneCase: Decodable {
        let kind: PlanSport
        let zone: PlanZone
        let thresholds: PlanThresholds
        let expected: ZoneTarget
    }

    private struct FTPCase: Decodable {
        let watts: Double
        let expected: Int
    }

    private struct PaceCase: Decodable {
        let longer: PlanTests.Effort
        let shorter: PlanTests.Effort
        let per: Double
        let expected: Int?
    }

    private struct SeasonCase: Decodable {
        let name: String
        let answers: TrainingSeasonInput
        let profile: PlanProfile
        let changes: [String: Double]
        let expected: TrainingSeason
        let testWeeks: [Bool]
        let workouts: [WorkoutsCase]
        let adjusted: [AdjustedCase]
        let checks: [CheckCase]
    }

    private struct WorkoutsCase: Decodable {
        let index: Int
        let expected: [PlanWorkout?]
    }

    private struct AdjustedCase: Decodable {
        let index: Int
        let health: PlanHealth
        let expected: AdjustedWeek
    }

    private struct CheckCase: Decodable {
        let kind: String
        let done: [DoneSession]
        let states: [PlanWeekState]
        let today: String
        let expected: Proposal?
    }

    private struct Proposal: Decodable {
        let reason: PlanEndReason
        let changes: Changes
    }

    /// The answers a proposal changes. The rest stay as they were.
    private struct Changes: Decodable {
        let from: String
        let races: [SeasonRace]
        let crossTrain: Bool?
        let racedBefore: Bool
        let usualMinutes: Int?
        let usualBySport: BySport<Int>?
        let longest: BySport<Int>?
        let careful: [PlanSport]?
        let afterBreak: Bool?

        func applied(to answers: TrainingSeasonInput) -> TrainingSeasonInput {
            var answers = answers
            answers.from = from
            answers.races = races
            answers.crossTrain = crossTrain ?? answers.crossTrain
            answers.racedBefore = racedBefore
            answers.usualMinutes = usualMinutes ?? answers.usualMinutes
            answers.usualBySport = usualBySport ?? answers.usualBySport
            answers.longest = longest ?? answers.longest
            answers.careful = careful ?? answers.careful
            answers.afterBreak = afterBreak ?? answers.afterBreak
            return answers
        }
    }

    private static func fixture() throws -> Fixture {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("contracts/fixtures/plan-parity.json")
        return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    }

    // MARK: - Every season

    @Test("Every season's weeks, workouts, changed weeks and proposals are the TypeScript's")
    func seasons() throws {
        let cases = try Self.fixture().seasons
        #expect(cases.count >= 40)
        for season in cases {
            let settings = PlanSettings.profile(season.profile).changed(by: season.changes)
            let plan = TrainingSeason(season.answers, settings: settings)
            check(plan, season)
            #expect(plan.weeks.testWeeks == season.testWeeks, "\(season.name): test weeks")
            guard plan.weeks.count == season.expected.weeks.count else { continue }
            for workouts in season.workouts {
                let made = plan.weeks.workouts(ofWeek: workouts.index, settings: settings)
                #expect(made == workouts.expected, "\(season.name): workouts of week \(workouts.index + 1)")
            }
            for adjusted in season.adjusted {
                #expect(
                    plan.weeks[adjusted.index].adjusted(for: adjusted.health) == adjusted.expected,
                    "\(season.name): week \(adjusted.index + 1) changed for \(adjusted.health)"
                )
            }
            for check in season.checks {
                let progress = PlanProgress(
                    answers: season.answers, weeks: plan.weeks, done: check.done, states: check.states, today: check.today, settings: settings
                )
                let expected = check.expected.map { PlanProposal(reason: $0.reason, answers: $0.changes.applied(to: season.answers)) }
                #expect(progress.proposal == expected, "\(season.name): \(check.kind) on \(check.today)")
            }
        }
    }

    /// Week by week, because a whole season that differs can't be read.
    private func check(_ plan: TrainingSeason, _ season: SeasonCase) {
        #expect(plan.blocks == season.expected.blocks, "\(season.name): blocks")
        #expect(plan.warnings == season.expected.warnings, "\(season.name): warnings")
        #expect(plan.legDay == season.expected.legDay, "\(season.name): leg day")
        #expect(plan.weeks.count == season.expected.weeks.count, "\(season.name): how many weeks")
        for (week, expected) in zip(plan.weeks, season.expected.weeks) where week != expected {
            Issue.record("\(season.name): week \(expected.number) is \(week), not \(expected)")
            break
        }
    }

    // MARK: - Settings and targets

    @Test("Every changed setting is held to the same limits")
    func settings() throws {
        for (index, settings) in try Self.fixture().settings.enumerated() {
            #expect(PlanSettings.profile(settings.profile).changed(by: settings.changes) == settings.expected, "settings[\(index)]")
        }
    }

    @Test("Zones, and the thresholds a test gives")
    func targets() throws {
        let fixture = try Self.fixture()
        for zone in fixture.zoneTargets {
            #expect(ZoneTarget(zone.kind, zone.zone, zone.thresholds) == zone.expected, "\(zone.kind) zone \(zone.zone) \(zone.thresholds)")
        }
        for test in fixture.ftp {
            #expect(PlanTests.ftp(fromTwentyMinutes: test.watts) == test.expected, "\(test.watts) W")
        }
        for test in fixture.thresholdPaces {
            #expect(PlanTests.thresholdPace(longer: test.longer, shorter: test.shorter, per: test.per) == test.expected, "\(test.longer)")
        }
    }

    // MARK: - Constants

    @Test("The generator's number, the limits and the profiles are the same")
    func limits() throws {
        let fixture = try Self.fixture()
        #expect(TrainingPlanRecord.currentGenerator == fixture.generator)
        var limits = PlanSettings.limits.mapValues { [$0.least, $0.most, $0.step] }
        for (path, limit) in PlanSettings.distanceLimits { limits["distance.\(path)"] = [limit.least, limit.most, limit.step] }
        #expect(limits == fixture.constants.limits)
        #expect(Dictionary(uniqueKeysWithValues: PlanProfile.allCases.map { ($0.rawValue, PlanSettings.profile($0)) }) == fixture.constants.profiles)
    }

    @Test("The zones' and the workouts' numbers are the same")
    func workoutConstants() throws {
        let zones = try Self.fixture().constants.zones
        func byZone<Value>(_ ranges: [PlanRange<Value>]) -> [String: PlanRange<Value>] {
            Dictionary(uniqueKeysWithValues: PlanZone.allCases.map { (String($0.rawValue), ranges[$0.rawValue - 1]) })
        }
        #expect(byZone(PlanZones.effort) == zones.effort)
        #expect(byZone(PlanZones.heartRate) == zones.heartRate)
        #expect(byZone(PlanZones.shares.swim) == zones.swim)
        #expect(byZone(PlanZones.shares.ride) == zones.ride)
        #expect(byZone(PlanZones.shares.run) == zones.run)

        let workouts = try Self.fixture().constants.workouts
        #expect(PlanWorkoutRules.warmUp == workouts.warmUp)
        for name in [PlanWorkoutName.steady, .threshold, .short, .racePace] {
            #expect(PlanWorkoutRules.repeatMinutes(name) == workouts.repeat[name.rawValue])
        }
        for distance in RaceDistance.allCases { #expect(PlanWorkoutRules.raceZone(distance) == workouts.raceZone[distance.rawValue]) }
        #expect(PlanWorkoutRules.recover == workouts.recover)
        #expect(PlanWorkoutRules.longRaceEvery == workouts.longRaceEvery)
        #expect(PlanWorkoutRules.longRaceRoom == workouts.longRaceRoom)
        #expect(PlanWorkoutRules.longRaceCoolDown == workouts.longRaceCoolDown)
        #expect(PlanWorkoutRules.testEvery == workouts.testEvery)
        for sport in PlanSport.allCases {
            let test = PlanWorkoutRules.test[sport]
            #expect(TestConstants(least: test.least, warmUp: test.warmUp, efforts: test.efforts, between: test.between) == workouts.test[sport])
        }
    }

    @Test("The numbers for soreness, illness and falling behind are the same")
    func healthConstants() throws {
        let health = try Self.fixture().constants.health
        #expect(Dictionary(uniqueKeysWithValues: SoreArea.allCases.map { ($0.rawValue, PlanHealthRules.loads($0)) }) == health.loads)
        #expect(PlanHealthRules.bone == health.bone)
        #expect(health.pain == ["fine": PlanHealthRules.finePain, "most": PlanHealthRules.mostPain])
        #expect(PlanHealthRules.easedLong == health.easedLong)
        #expect(PlanHealthRules.instead == health.instead)
        #expect(PlanHealthRules.insteadMost == health.insteadMost)
        #expect(PlanHealthRules.headColdMost == health.headColdMost)
        #expect(PlanHealthRules.shortest == health.shortest)
        #expect(PlanHealthRules.daysOff.map { BackConstants(upTo: $0.upTo, share: $0.share, hard: $0.hard) } == health.daysOff)
        #expect(try Self.fixture().constants.progress == [
            "behind": PlanProgressRules.behind, "weeks": Double(PlanProgressRules.weeks), "breakDays": Double(PlanProgressRules.breakDays),
            "quietDays": Double(PlanProgressRules.quietDays), "longestDays": Double(PlanProgressRules.longestDays),
            "afterBreak": PlanProgressRules.afterBreak
        ])
    }

    // MARK: - From what is saved

    @Test("A saved plan gives back the answers it was made from")
    func savedAnswers() throws {
        for season in try Self.fixture().seasons {
            let record = TrainingPlanRecord(
                id: "plan", userId: "user", createdAt: Date(timeIntervalSince1970: 0), from: season.answers.from, generator: 1,
                status: .known(.active), races: season.answers.races.map { PlanRace($0) }, answers: PlanAnswers(season.answers),
                profile: .known(season.profile), settings: season.changes
            )
            #expect(record.input == season.answers, "\(season.name)")
            #expect(record.season?.weeks.count == season.expected.weeks.count, "\(season.name)")
        }
    }

    @Test("A day that isn't one, or a plan from a newer app, gives no weeks")
    func unreadable() {
        var plan = TrainingPlanRecord.mock
        #expect(plan.season?.weeks.isEmpty == false)
        plan = TrainingPlanRecord(
            id: plan.id, userId: plan.userId, createdAt: plan.createdAt, from: "2027-02-30", generator: 1, status: plan.status,
            races: plan.races, answers: plan.answers, profile: plan.profile
        )
        #expect(plan.season == nil)
        plan = TrainingPlanRecord(
            id: plan.id, userId: plan.userId, createdAt: plan.createdAt, from: "2027-01-04", generator: 2, status: plan.status,
            races: plan.races, answers: plan.answers, profile: plan.profile
        )
        #expect(plan.season == nil)
    }

    @Test("Days count over leap years, months and years", arguments: [
        ("2027-12-31", 1, "2028-01-01", 6), ("2028-02-28", 1, "2028-02-29", 2), ("2028-02-28", 2, "2028-03-01", 3),
        ("2027-03-01", -1, "2027-02-28", 7), ("2000-02-28", 366, "2001-02-28", 3), ("1969-12-31", 1, "1970-01-01", 4)
    ])
    func days(start: String, days: Int, end: String, weekday: Int) {
        #expect(PlanDay.adding(days, to: start) == end)
        #expect(PlanDay.days(from: start, to: end) == days)
        #expect(PlanDay.weekday(end) == weekday)
    }
}

// MARK: - The fixture's constants

private struct PlanConstants: Decodable {
    let limits: [String: [Double]]
    let profiles: [String: PlanSettings]
    let zones: ZoneConstants
    let workouts: WorkoutConstants
    let health: HealthConstants
    let progress: [String: Double]
}

private struct ZoneConstants: Decodable {
    let effort: [String: PlanRange<Int>]
    let ride: [String: PlanRange<Double>]
    let run: [String: PlanRange<Double>]
    let swim: [String: PlanRange<Double>]
    let heartRate: [String: PlanRange<Double>]
}

private struct WorkoutConstants: Decodable {
    let warmUp: Int
    let `repeat`: [String: BySport<Int>]
    let raceZone: [String: PlanZone]
    let recover: BySport<Int>
    let longRaceEvery: Int
    let longRaceRoom: Int
    let longRaceCoolDown: Int
    let testEvery: Int
    let test: BySport<TestConstants>
}

private struct TestConstants: Decodable, Equatable {
    let least: Int
    let warmUp: Int
    let efforts: [Int]
    let between: Int
}

private struct HealthConstants: Decodable {
    let loads: [String: [PlanSport]]
    let bone: [SoreArea]
    let pain: [String: Int]
    let easedLong: Double
    let instead: BySport<[PlanSport]>
    let insteadMost: BySport<Int>
    let headColdMost: Int
    let daysOff: [BackConstants]
    let shortest: Int
}

private struct BackConstants: Decodable, Equatable {
    let upTo: Int
    let share: Double
    let hard: Bool
}
