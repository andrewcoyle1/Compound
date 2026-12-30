//
//  KeptQuestion.swift
//  Compound
//
//  A question for the coach that waits on this phone until it can be asked: the day's messages ran
//  out, the coach was down, or there was no signal. It is never sent by itself.
//

import Foundation

struct KeptQuestion: Codable, Equatable, Sendable {
    let text: String
    let keptAt: Date

    enum CodingKeys: String, CodingKey {
        case text
        case keptAt = "kept_at"
    }
}

/// The kept questions of each account, oldest first. On this phone only, like a meal or workout that
/// isn't finished.
struct KeptQuestionStore {

    let defaults: UserDefaults

    private func key(_ userId: String) -> String { "coach_kept_questions_\(userId)" }

    func questions(userId: String) -> [KeptQuestion] {
        guard let data = defaults.data(forKey: key(userId)) else { return [] }
        return (try? JSONDecoder().decode([KeptQuestion].self, from: data)) ?? []
    }

    func save(_ questions: [KeptQuestion], userId: String) {
        guard !questions.isEmpty, let data = try? JSONEncoder().encode(questions) else {
            defaults.removeObject(forKey: key(userId))
            return
        }
        defaults.set(data, forKey: key(userId))
    }
}
