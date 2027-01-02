//
//  LightDayTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// Whether a workout is lighter than planned, and why.
@MainActor
struct LightDayTests {

    private nonisolated static let now = Date(timeIntervalSince1970: 1_798_891_200)

    private func block(_ deload: DeloadType) -> Mesocycle {
        Mesocycle(
            id: "block", authorId: "me", name: "Block", icon: "dumbbell", colour: "#FF0000", numMicrocycles: 4, deload: deload,
            periodisation: false, workoutTemplates: [], dateCreated: .distantPast
        )
    }

    private let ask = LighterAsk(day: now, mesocycleId: "block", round: 2, templateId: "legs")

    private func day(_ template: String = "legs", round: Int? = 2, _ deload: DeloadType = .none, in now: Date = now) -> LightDay? {
        LightDay(templateId: template, round: round, mesocycle: block(deload), ask: ask, now: now)
    }

    @Test("Asked for, it is only that workout, in that round, on that day")
    func asked() {
        #expect(day() == .asked)
        #expect(day("push") == nil)
        #expect(day(round: 3) == nil)
        #expect(day(round: nil) == nil)
        #expect(day(in: Self.now.addingTimeInterval(86_400)) == nil)
    }

    @Test("An easy round is light without asking, and stays the one reason")
    func easyRound() {
        #expect(LightDay(templateId: "legs", round: 1, mesocycle: block(.start), ask: nil, now: Self.now) == .easyRound)
        #expect(LightDay(templateId: "legs", round: 1, mesocycle: block(.start), ask: LighterAsk(
            day: Self.now, mesocycleId: "block", round: 1, templateId: "legs"
        ), now: Self.now) == .easyRound)
    }

    @Test("It is kept on the phone, and forgotten at sign-out")
    func kept() async throws {
        let defaults = try #require(UserDefaults(suiteName: "LightDayTests"))
        defer { defaults.removePersistentDomain(forName: "LightDayTests") }
        let manager = await TestManagers.signedInMacrocycleManager(userDefaults: defaults)
        manager.askForLighter(ask)
        #expect(await TestManagers.signedInMacrocycleManager(userDefaults: defaults).lighterAsk == ask)
        manager.signOut()
        #expect(await TestManagers.signedInMacrocycleManager(userDefaults: defaults).lighterAsk == nil)
    }
}
