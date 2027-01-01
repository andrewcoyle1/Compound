//
//  TrainingHabitAgendaTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// Picked days, what waits on them and when it asks. Weeks run from Monday; December 28, 2026 is one.
struct TrainingHabitAgendaTests {

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        calendar.timeZone = TimeZone(identifier: "America/New_York") ?? .current
        calendar.firstWeekday = 2
        return calendar
    }()

    private static func date(_ day: Int, hour: Int = 12, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute)) ?? .distantPast
    }

    /// Monday, Wednesday and Friday at half past five.
    private func agenda(
        workouts: [Date], now: Date, memory: TrainingHabitAgenda.Memory = .init(), reminds: Bool = true, goal: Int = 3
    ) -> TrainingHabitAgenda {
        TrainingHabitAgenda(
            habit: TrainingHabit(days: [1, 3, 5], cue: "After work", minutes: 17 * 60 + 30, reminds: reminds),
            goal: goal, workouts: workouts, memory: memory, now: now, calendar: Self.calendar
        )
    }

    @Test("A picked day waits until its workout is done")
    func today() {
        let before = agenda(workouts: [Self.date(14)], now: Self.date(16))
        #expect(before.isToday)
        #expect(!before.isLate)
        let after = agenda(workouts: [Self.date(14), Self.date(16, hour: 11)], now: Self.date(16))
        #expect(!after.isToday)
        #expect(after.hasTrainedToday)
        #expect(after.nextDay == Self.calendar.startOfDay(for: Self.date(18)))
    }

    @Test("A day gone by with nothing done since is missed, and waits the day after")
    func missed() {
        let agenda = agenda(workouts: [Self.date(14)], now: Self.date(17))
        #expect(agenda.missed == 1)
        #expect(agenda.isLate && agenda.waitsToday)
        #expect(!agenda.isToday)
        #expect(!agenda.asksAboutTime)
    }

    @Test("Two in a row ask whether the moment is right")
    func twoMissed() {
        #expect(agenda(workouts: [Self.date(14)], now: Self.date(19)).asksAboutTime)
    }

    /// Tuesday instead of Wednesday: the week needs one more, so Wednesday lets go.
    @Test("Training on a day that wasn't picked counts")
    func anotherDay() {
        let agenda = agenda(workouts: [Self.date(14), Self.date(15)], now: Self.date(17))
        #expect(agenda.missed == 0)
        #expect(!agenda.waitsToday)
    }

    @Test("Nothing before the days were picked was missed")
    func changed() {
        let agenda = agenda(workouts: [Self.date(1)], now: Self.date(17), memory: .init(changedOn: Self.date(17)))
        #expect(agenda.missed == 0)
    }

    @Test("Moved to tomorrow, today is free and tomorrow waits")
    func moved() {
        let memory = TrainingHabitAgenda.Memory(movedOn: Self.date(16))
        #expect(!agenda(workouts: [Self.date(14)], now: Self.date(16), memory: memory).waitsToday)
        #expect(agenda(workouts: [Self.date(14)], now: Self.date(17), memory: memory).isToday)
    }

    @Test("It asks once a day at most, and stops after three")
    func reminders() {
        let reminders = agenda(workouts: [Self.date(14)], now: Self.date(15)).reminders
        #expect(reminders.map(\.date) == [Self.date(16, hour: 17, minute: 30), Self.date(17, hour: 17, minute: 30), Self.date(18, hour: 17, minute: 30)])
        #expect(reminders.map(\.reason) == [.picked, .stillNext, .stillNext])
        // Those three went by: nothing more, however long it takes.
        #expect(agenda(workouts: [Self.date(14)], now: Self.date(19)).reminders.isEmpty)
        #expect(agenda(workouts: [Self.date(14)], now: Self.date(15), reminds: false).reminders.isEmpty)
    }

    @Test("The last one a week needs says so")
    func lastOfWeek() {
        let reminders = agenda(workouts: [Self.date(14), Self.date(15)], now: Self.date(15, hour: 13)).reminders
        #expect(reminders.first?.reason == .picked)
        #expect(reminders.dropFirst().first?.reason == .lastOfWeek)
    }

    @Test("A reminder never says that something was missed")
    func words() {
        let habit = TrainingHabit(days: [1], cue: "After work", minutes: 1_050)
        let picked = TrainingReminderWords(.picked, habit: habit, next: ("Pull Day", 45))
        #expect(picked.title == "After work, I train")
        #expect(picked.body == "Pull Day is next, about 45 minutes.")
        let next = TrainingReminderWords(.stillNext, habit: habit, next: ("Pull Day", 45))
        #expect(next.title == "Pull Day is still next")
        #expect(next.body == "Ten minutes counts too.")
        #expect(TrainingReminderWords(.lastOfWeek, habit: habit, next: nil).title == "One more makes your week")
        #expect(TrainingReminderWords(.picked, habit: habit, next: nil, filledRun: 8).title == "8 weeks, and still going")
    }
}

struct TrainingHabitTests {

    @Test("The settings keep the plan, and giving it up leaves none")
    func settings() {
        var settings = PrivateUserSettings()
        #expect(settings.trainingHabit == nil)
        let habit = TrainingHabit(days: [5, 1, 1, 9], cue: "At lunch", minutes: 750, identity: "who keeps going", reminds: true)
        #expect(habit.days == [1, 5])
        settings.setTrainingHabit(habit)
        #expect(settings.trainingHabit == habit)
        settings.setTrainingHabit(nil)
        #expect(settings.trainingHabit == nil)
        #expect(settings.pushTrainingReminders == false)
        // Saves merge, so the days are emptied, never left out.
        #expect(settings.trainingDays == [])
    }

    @Test("Words that count the days follow them")
    func identity() {
        let habit = TrainingHabit(days: [1, 3, 5], cue: "After work", minutes: 1_050, identity: TrainingHabit.trainsWeekly(3))
        #expect(habit.on([1, 4]).identity == "who trains 2 times a week")
        #expect(habit.on([1]).identity == "who trains once a week")
        var own = habit
        own.identity = "who keeps going"
        #expect(own.on([1]).identity == "who keeps going")
        #expect(habit.cueInside == "after work")
    }
}
