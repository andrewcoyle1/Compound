//
//  SettingCatalogTests.swift
//  CompoundUnitTests
//

import Foundation
import SwiftUI
import Testing
@testable import Compound

@MainActor
struct SettingValuesTests {
    private let metric = Locale(identifier: "en_IE")

    /// Something else than ours, for any setting.
    private func other(_ value: SettingValue, for key: SettingKey) -> SettingValue {
        switch value {
        case .flag(let isOn): .flag(!isOn)
        case .option(let id): .option(key.options.first { $0.id != id }?.id ?? id)
        case .hour(let hour): .hour(hour - 1)
        case .rest(let times): .rest(RestTimes(heavy: times.heavy + 60, big: times.big + 30, small: times.small - 15))
        }
    }

    /// A key that reads one field and writes another would say it saved and do nothing.
    @Test("Every Setting Reads Back What Was Set And Moves No Other", arguments: SettingKey.allCases)
    func testRoundTrip(key: SettingKey) {
        let ours = SettingValues.ours(locale: metric)
        var values = ours
        let changed = other(ours[key], for: key)
        #expect(changed != ours[key])
        values[key] = changed

        #expect(values[key] == changed)
        for unmoved in SettingKey.allCases where unmoved != key { #expect(values[unmoved] == ours[unmoved]) }
    }

    @Test("Every Setting Has Something To Pick And Words To Be Found By", arguments: SettingKey.allCases)
    func testIsDescribed(key: SettingKey) {
        #expect(!key.title.isEmpty)
        #expect(!key.detail.isEmpty)
        #expect(!key.words.isEmpty)
        #expect(key.page.keys.contains(key))
        if case .option(let id) = SettingValues.ours(locale: metric)[key] {
            #expect(key.options.contains { $0.id == id })
        }
    }

    @Test("Units Are The Region's Until They Are Picked, And Distance Follows Height")
    func testUnits() {
        let american = SettingUnits(user: UserModel(userId: "me"), locale: Locale(identifier: "en_US"))
        #expect(american == SettingUnits(weight: .pounds, height: .inches, distance: .miles))

        let user = UserModel(userId: "me", submittedLengthUnitPreference: .inches)
        #expect(SettingUnits(user: user, locale: metric) == SettingUnits(weight: .kilograms, height: .inches, distance: .miles))
    }

    @Test("Changing One Rest Leaves The Others Where They Were")
    func testRest() {
        var settings = WorkoutSettings(authorId: "me")
        #expect(settings.restTimes == RestTimes(heavy: 180, big: 120, small: 90))

        settings.restTimes.big = 150
        #expect(settings.restTimes == RestTimes(heavy: 180, big: 150, small: 90))
        #expect(settings.restDurationsByExerciseType[ExerciseType.isolationUpper.rawValue] == nil)

        settings.restTimes.heavy = 240
        settings.restTimes = .ours
        #expect(settings.restDurationsByExerciseType.isEmpty)
    }

    @Test("A Heavy Set Rests For The Heavy Time, And Core Work Keeps Its Own")
    func testHeavyRest() {
        var settings = WorkoutSettings(authorId: "me")
        settings.restDurationsByExerciseType[ExerciseType.core.rawValue] = 45
        settings.restTimes = RestTimes(heavy: 240, big: 150, small: 60)

        func rest(_ type: ExerciseType, _ reps: Int?) -> Int {
            RestDurationRules.baseRestDuration(
                settings: settings, context: RestDurationRules.ExerciseContext(restOverrideSeconds: nil, exerciseTypeRawValue: type.rawValue), reps: reps
            )
        }
        #expect(rest(.compoundLower, 5) == 240)
        #expect(rest(.compoundUpper, 8) == 150)
        #expect(rest(.isolationUpper, 5) == 60)
        #expect(rest(.core, 5) == 45)
    }
}

/// The words come from people who don't know ours.
@MainActor
struct SettingSearchTests {
    private let search = SettingSearch()

    private nonisolated static let words: [(String, SettingFind)] = [
        ("too loud", .setting(.restSound)),
        ("stop the beeping noise", .setting(.restSound)),
        ("pounds", .setting(.weight)),
        ("lbs", .setting(.weight)),
        ("why does it vibrate", .setting(.restTap)),
        ("rest longer", .setting(.rest)),
        ("who sees me", .place(.whoSees)),
        ("log out", .place(.signOut)),
        ("screen goes black", .setting(.screenOn)),
        ("monday", .setting(.weekDay)),
        ("miles", .setting(.distance)),
        ("strava", .place(.connections)),
        ("reset", .place(.startOver)),
        ("hide my weight", .place(.progress)),
        ("breakfast", .setting(.meals))
    ]

    @Test("Your Own Words Find It", arguments: words)
    func testWords(words: String, find: SettingFind) {
        let results = search.results(for: words)
        #expect(results.found.prefix(3).contains(find), "\(words) found \(results.found.map(\.id))")
        #expect(!results.isClosest)
    }

    private nonisolated static let typos: [(String, SettingFind)] = [
        ("puonds", .setting(.weight)),
        ("vibarte", .setting(.restTap)),
        ("kilomters", .setting(.distance)),
        ("Notificaton", .setting(.likes))
    ]

    @Test("A Misspelling Still Finds It", arguments: typos)
    func testTypos(words: String, find: SettingFind) {
        #expect(search.results(for: words).found.contains(find), "\(words) found \(search.results(for: words).found.map(\.id))")
    }

    @Test("A Word We Don't Know Shows The Closest, Never Nothing")
    func testNothing() {
        let results = search.results(for: "zzxqj")
        #expect(results.isClosest)
        #expect(results.found.count == 3)
        #expect(search.results(for: "  ").found.isEmpty)
    }

    @Test("What The Phone Decides Is Answered", arguments: ["dark mode", "bigger letters", "stone", "change my password"])
    func testAnswers(words: String) {
        #expect(search.results(for: words).answer != nil)
    }

    @Test("Letters Between Two Words", arguments: [("rest", "rest", 0), ("rset", "rest", 1), ("kilo", "kilos", 1), ("", "abc", 3), ("beep", "loud", 4)])
    func testDistance(first: String, second: String, expected: Int) {
        #expect(SettingSearch.distance(first, second) == expected)
    }
}

@MainActor
struct JustNowLogTests {
    @Test("What We Did Is Kept Once Each, Newest First, For A Day")
    func testLog() {
        let log = JustNowLog(defaults: TestManagers.scratchDefaults("just-now"))
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        log.add(.keptScreenOn, at: now.addingTimeInterval(-600))
        log.add(.beeped, at: now.addingTimeInterval(-300))
        log.add(.beeped, at: now.addingTimeInterval(-60))

        #expect(log.events(now: now).map(\.kind) == [.beeped, .keptScreenOn])
        #expect(log.events(now: now).first?.date == now.addingTimeInterval(-60))
        #expect(log.events(now: now.addingTimeInterval(25 * 60 * 60)).isEmpty)
    }
}
