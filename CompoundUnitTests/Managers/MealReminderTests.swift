//
//  MealReminderTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
import UserNotifications
@testable import Compound

/// The meal reminders: a week of them, without the meals already logged, the day off or a break.
@MainActor
struct MealReminderTests {

    private let calendar = Calendar.current

    /// Seven in the morning, so that all of the day's are still to come.
    private var now: Date { at(7) }

    private func at(_ hour: Int, day: Int = 0) -> Date {
        let start = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_790_000_000))
        return calendar.date(byAdding: DateComponents(day: day, hour: hour), to: start) ?? start
    }

    private func meal(_ hour: Int, isEmpty: Bool = false) -> MealLogModel {
        let item = MealItemModel(itemId: "i", sourceType: .ingredient, sourceId: "f", displayName: "Oats", amount: 1, unit: "g")
        return MealLogModel(authorId: "me", dayKey: at(hour).dayKey, date: at(hour), items: isEmpty ? [] : [item])
    }

    private func reminders(
        meals: [MealLogModel] = [], dayOff: Int? = nil, quietUntil: Date? = nil, now: Date? = nil
    ) -> [LocalReminder] {
        MealReminder.reminders(meals: meals, dayOff: dayOff, quietUntil: quietUntil, now: now ?? self.now)
    }

    @Test("Test A Week Of Meals Is Asked For Quietly, Each Opening Nutrition")
    func testAWeek() throws {
        let all = reminders()

        #expect(all.map(\.id) == MealReminder.ids)
        #expect(all.prefix(3).map { calendar.component(.hour, from: $0.date) } == [8, 12, 18])
        let request = try #require(all.first).request
        #expect(request.content.interruptionLevel == .passive)
        #expect(DeepLink(pushUserInfo: request.content.userInfo) == .tab(.nutrition))
        #expect(request.trigger?.repeats == false)
    }

    @Test("Test A Meal Already Logged Is Not Asked For That Day")
    func testLogged() {
        let all = reminders(meals: [meal(12), meal(8, isEmpty: true)])

        #expect(all.count == MealReminder.ids.count - 1)
        #expect(all.prefix(3).map { calendar.component(.hour, from: $0.date) } == [8, 18, 8])
    }

    @Test("Test One Whose Time Has Passed Is Left Out")
    func testPassed() {
        #expect(reminders(now: at(13)).first?.date == calendar.date(bySettingHour: 18, minute: 30, second: 0, of: at(13)))
    }

    @Test("Test The Day Off Is Left Out")
    func testDayOff() {
        let weekday = calendar.component(.weekday, from: now)
        let all = reminders(dayOff: weekday)

        #expect(all.count == MealReminder.ids.count - 3)
        #expect(all.allSatisfy { calendar.component(.weekday, from: $0.date) != weekday })
    }

    @Test("Test A Break Is Quiet Until It Ends")
    func testBreak() {
        #expect(reminders(quietUntil: .distantFuture).isEmpty)
        #expect(reminders(quietUntil: at(0, day: 2)).first.map { calendar.isDate($0.date, inSameDayAs: at(0, day: 2)) } == true)
    }

    /// iOS keeps the soonest 64 for an app and drops the rest without a word.
    @Test("Test Everything Pending At Once Fits What iOS Keeps")
    func testFits() {
        #expect(PushManager.accountReminderIDs.count <= 64)
        #expect(Set(PushManager.accountReminderIDs).count == PushManager.accountReminderIDs.count)
    }

    @Test("Test A Weigh-In Asked For Later In The Day Says Nothing Of Breakfast")
    func testWeighInWords() {
        #expect(WeighInReminder(minutes: 7 * 60).words == "Step on the scale before breakfast.")
        #expect(WeighInReminder(minutes: 20 * 60).words == "Step on the scale and log it.")
    }
}
