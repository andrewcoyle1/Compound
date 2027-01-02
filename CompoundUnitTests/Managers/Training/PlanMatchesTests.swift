//
//  PlanMatchesTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// Which planned sessions are done, and what Apple Health offers.
struct PlanMatchesTests {

    private let week = PlanWeek(
        number: 3, monday: "2027-01-18", phase: .base, toward: .half, isEasier: false, minutes: 300,
        sessions: [
            PlanSession(day: "2027-01-18", kind: .lift, effort: .full, minutes: 50),
            PlanSession(day: "2027-01-19", kind: .ride, effort: .hard, minutes: 60),
            PlanSession(day: "2027-01-20", kind: .run, effort: .easy, minutes: 40),
            PlanSession(day: "2027-01-20", kind: .swim, effort: .easy, minutes: 35),
            PlanSession(day: "2027-01-23", kind: .ride, effort: .easy, minutes: 110, isLong: true),
            PlanSession(day: "2027-01-23", kind: .run, effort: .easy, minutes: 20, isBrick: true)
        ]
    )

    private func record(moved: [PlanMovedSession]? = nil, skipped: [Int]? = nil, sore: [PlanSoreSpot]? = nil) -> PlanWeekRecord {
        PlanWeekRecord(planId: "plan", userId: "me", monday: "2027-01-18", sore: sore, moved: moved, skipped: skipped)
    }

    private func done(
        _ id: String, _ kind: PlanSport, on day: String, minutes: Int = 45, healthId: UUID? = nil, index: Int? = nil
    ) -> CardioSession {
        CardioSession(
            id: id, userId: "me", createdAt: Date(timeIntervalSince1970: 0), day: day, kind: .known(kind), minutes: minutes,
            source: .known(healthId == nil ? .manual : .health), healthId: healthId?.uuidString, planId: index == nil ? nil : "plan",
            plannedIndex: index
        )
    }

    /// At noon, by the phone's own clock.
    private func activity(_ kind: HealthActivity.Kind, on day: String, minutes: Double = 45, source: String = "Watch") throws -> HealthActivity {
        let start = try #require(Date(dayKey: day)).addingTimeInterval(12 * 3600)
        return HealthActivity(
            id: UUID(), kind: kind, start: start, end: start.addingTimeInterval(minutes * 60), duration: minutes * 60, source: source
        )
    }

    private func matches(
        _ saved: [CardioSession] = [], _ activities: [HealthActivity] = [], record: PlanWeekRecord? = nil
    ) -> PlanMatches {
        PlanMatches(week: week, planId: "plan", record: record, saved: saved, activities: activities)
    }

    private func doneIds(_ matches: PlanMatches) -> [Int: String] {
        Dictionary(uniqueKeysWithValues: matches.planned.compactMap { planned in planned.done.map { (planned.index, $0.id) } })
    }

    @Test("The same sport on the same day stands for the planned one, whatever its length")
    func sameDay() {
        let matches = matches([done("ride", .ride, on: "2027-01-19", minutes: 20), done("run", .run, on: "2027-01-21")])
        #expect(doneIds(matches) == [1: "ride"])
        #expect(matches.extra.map(\.id) == ["run"])
        #expect(matches.doneMinutes == 65)
    }

    @Test("A moved session is done on its new day, and not on its old one")
    func moved() {
        let record = record(moved: [PlanMovedSession(index: 1, toDay: "2027-01-21")])
        #expect(doneIds(matches([done("new", .ride, on: "2027-01-21")], record: record)) == [1: "new"])
        #expect(matches([done("old", .ride, on: "2027-01-19")], record: record).extra.map(\.id) == ["old"])
        let shown = matches(record: record).planned
        #expect(shown.map(\.index) == [0, 2, 3, 1, 4, 5])
        #expect(shown.first { $0.index == 1 }?.isMoved == true)
    }

    @Test("A day outside the week moves nothing")
    func movedAway() {
        let record = record(moved: [PlanMovedSession(index: 1, toDay: "2027-01-26")])
        #expect(matches(record: record).planned.allSatisfy { !$0.isMoved })
    }

    @Test("With two of one sport on a day, the nearest in length goes first")
    func twoOfOne() {
        let record = record(moved: [PlanMovedSession(index: 2, toDay: "2027-01-23")])
        let matches = matches([done("short", .run, on: "2027-01-23", minutes: 18), done("long", .run, on: "2027-01-23", minutes: 30)], record: record)
        #expect(doneIds(matches) == [5: "short", 2: "long"])
        #expect(matches.extra.isEmpty)
        #expect(doneIds(self.matches([done("only", .run, on: "2027-01-23", minutes: 37)], record: record)) == [2: "only"])
    }

    @Test("A session saved for a planned one stays with it on another day")
    func savedForOne() {
        #expect(doneIds(matches([done("late", .ride, on: "2027-01-21", index: 1)])) == [1: "late"])
    }

    @Test("Health offers what isn't counted yet, and says what it would stand for")
    func offers() throws {
        let ride = try activity(.ride, on: "2027-01-19")
        let extra = try activity(.run, on: "2027-01-22")
        let lift = try activity(.lift, on: "2027-01-18")
        let before = try activity(.run, on: "2027-01-17")
        let matches = matches([], [lift, extra, ride, before])
        #expect(matches.offers.map(\.id) == [ride.id, extra.id])
        #expect(matches.offers.map(\.index) == [1, nil])
        #expect(doneIds(matches).isEmpty)

        let session = CardioSession(matches.offers[0], id: "new", userId: "me", planId: "plan")
        #expect(session.healthId == ride.id.uuidString)
        #expect(session.minutes == 45)
        let after = self.matches([session], [lift, extra, ride, before])
        #expect(doneIds(after) == [1: "new"])
        #expect(after.offers.map(\.id) == [extra.id])
    }

    @Test("A copy of a counted one isn't offered")
    func copies() throws {
        let watch = try activity(.ride, on: "2027-01-19")
        let app = try activity(.ride, on: "2027-01-19", source: "App")
        #expect(matches([], [watch, app]).offers.count == 1)
        #expect(matches([done("ride", .ride, on: "2027-01-19", healthId: app.id)], [watch, app]).offers.isEmpty)
    }

    @Test("One marked done by hand isn't offered again, and a second one is")
    func byHand() throws {
        let saved = [done("ride", .ride, on: "2027-01-19", minutes: 60, index: 1)]
        let same = try activity(.ride, on: "2027-01-19", minutes: 58)
        let second = try activity(.ride, on: "2027-01-19", minutes: 15)
        #expect(matches(saved, [same]).offers.isEmpty)
        // They start at the same time here, but one app doesn't save two copies of one ride.
        let offers = matches(saved, [same, second]).offers
        #expect(offers.map(\.id) == [second.id])
        #expect(offers.map(\.index) == [nil])
    }

    @Test("A stopped sport's sessions are matched as what took their place")
    func swapped() {
        let record = record(sore: [PlanSoreSpot(area: .known(.calf), pain: 7, isWorse: false)])
        let matches = matches([done("ride", .ride, on: "2027-01-20")], record: record)
        // The run is an easy ride, and the run off the bike is left out.
        #expect(matches.planned.map(\.index) == [0, 1, 2, 3, 4])
        #expect(doneIds(matches) == [2: "ride"])
    }

    @Test("A skipped session says so, and can still be done")
    func skipped() {
        let record = record(skipped: [3])
        #expect(matches(record: record).planned.filter(\.isSkipped).map(\.index) == [3])
        #expect(doneIds(matches([done("swim", .swim, on: "2027-01-20")], record: record)) == [3: "swim"])
    }

    @Test("Sessions of another week are left alone")
    func otherWeek() {
        let matches = matches([done("run", .run, on: "2027-01-25"), done("ride", .ride, on: "2027-01-12", index: 1)])
        #expect(doneIds(matches).isEmpty && matches.extra.isEmpty)
        #expect(matches.doneMinutes == 0)
    }
}
