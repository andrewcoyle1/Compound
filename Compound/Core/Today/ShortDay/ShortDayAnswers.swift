//
//  ShortDayAnswers.swift
//  Compound
//

import Foundation

/// What was said each time Today asked whether a day was everything. Kept on this phone: a yes to a day that
/// counts anyway changes nothing saved, and has nowhere else to go.
struct ShortDayAnswers {

    private struct Entry: Codable {
        let dayKey: String
        /// Nil while it waits, and once the day after is over that is a question ignored.
        var answer: String?
    }

    /// Asked in the week's story, which says nothing about whether Today should ask less.
    private static let inStory = "story"
    private static let kept = 10

    let defaults: UserDefaults
    let userId: String

    private var key: String { "today_short_day_answers_\(userId)" }

    private var entries: [Entry] {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
    }

    func isAnswered(_ dayKey: String) -> Bool {
        entries.contains { $0.dayKey == dayKey && $0.answer != nil }
    }

    /// Whether to leave `day` alone, for what was said about the days before it.
    func restsQuestion(about day: Date, calendar: Calendar = .current) -> Bool {
        let past = entries.compactMap { entry -> ShortFoodDay.PastAnswer? in
            guard entry.dayKey != day.dayKey, entry.answer != Self.inStory, let asked = Date(dayKey: entry.dayKey),
                  let daysAgo = calendar.dateComponents([.day], from: calendar.startOfDay(for: asked), to: calendar.startOfDay(for: day)).day,
                  daysAgo > 0 else { return nil }
            return ShortFoodDay.PastAnswer(daysAgo: daysAgo, answer: entry.answer.flatMap(ShortFoodDay.Answer.init(rawValue:)) ?? .ignored)
        }
        return ShortFoodDay.rests(after: past)
    }

    func markShown(_ dayKey: String) {
        guard !entries.contains(where: { $0.dayKey == dayKey }) else { return }
        set(nil, for: dayKey)
    }

    func save(_ answer: ShortFoodDay.Answer, for dayKey: String) { set(answer.rawValue, for: dayKey) }

    func markAskedInStory(_ dayKey: String) { set(Self.inStory, for: dayKey) }

    /// Back to waiting for an answer.
    func clear(_ dayKey: String) { set(nil, for: dayKey) }

    private func set(_ answer: String?, for dayKey: String) {
        let others = entries.filter { $0.dayKey != dayKey }
        let all = (others + [Entry(dayKey: dayKey, answer: answer)]).suffix(Self.kept)
        guard let data = try? JSONEncoder().encode(Array(all)) else { return }
        defaults.set(data, forKey: key)
    }
}
