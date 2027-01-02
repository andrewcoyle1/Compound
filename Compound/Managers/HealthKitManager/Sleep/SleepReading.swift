//
//  SleepReading.swift
//  Compound
//
//  Reading how long somebody slept, which they are asked about once. The answer is kept on this phone, and
//  what was read is kept nowhere.
//

import Foundation

enum SleepAnswer: Codable, Equatable, Sendable {
    /// Asked on that day, and not answered.
    case asked(day: Date)
    case yes(day: Date)
    case declined
}

extension ReminderStore {
    /// Nil until they are asked.
    var sleepAnswer: SleepAnswer? {
        get { defaults.data(forKey: sleepKey).flatMap { try? JSONDecoder().decode(SleepAnswer.self, from: $0) } }
        nonmutating set { defaults.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: sleepKey) }
    }

    private var sleepKey: String { "sleep_answer_\(userId)" }
}

@MainActor
protocol SleepReading {
    /// This device has Apple Health.
    var canReadSleep: Bool { get }
    var sleepAnswer: SleepAnswer? { get }
    func answerAboutSleep(_ answer: SleepAnswer)
    /// Puts up Apple Health's own sheet. It never says what was picked there.
    func requestSleep() async throws
    /// Reads the last four weeks, for somebody who said yes.
    func readLastNight(now: Date) async
    /// Last night, when it was short and they said yes. Nil for every other reason too.
    func shortNight(now: Date) -> ShortNightReading?
}

extension SleepReading {
    /// For a conformer that has no Apple Health.
    var canReadSleep: Bool { false }
    var sleepAnswer: SleepAnswer? { nil }
    func answerAboutSleep(_ answer: SleepAnswer) { }
    func requestSleep() async throws { }
    func readLastNight(now: Date) async { }
    func shortNight(now: Date) -> ShortNightReading? { nil }

    var readsSleep: Bool {
        if case .yes = sleepAnswer { return true }
        return false
    }
}

#if canImport(HealthKit)
extension CoreInteractor {
    var canReadSleep: Bool { healthKitManager.canReadSleep() }

    var sleepAnswer: SleepAnswer? {
        // Observation can't see the phone's own store, so every answer bumps this.
        _ = healthKitManager.sleepAnswers
        return reminderStore?.sleepAnswer
    }

    func answerAboutSleep(_ answer: SleepAnswer) {
        reminderStore?.sleepAnswer = answer
        healthKitManager.onSleepAnswered()
    }

    func requestSleep() async throws {
        try await healthKitManager.requestAuthorisation(for: .sleep)
    }

    func readLastNight(now: Date) async {
        guard mayKeepData, readsSleep else { return }
        await healthKitManager.readLastNight(now: now)
    }

    func shortNight(now: Date) -> ShortNightReading? {
        // A day begins at four, as Today's meals do. Before that, last night isn't over.
        guard readsSleep, let night = healthKitManager.shortNight, Calendar.current.isDate(night.day, inSameDayAs: now),
              Calendar.current.component(.hour, from: now) >= 4 else { return nil }
        return night
    }
}
#endif
