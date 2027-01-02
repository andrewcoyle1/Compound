//
//  TogetherBar.swift
//  Compound
//
//  A challenge done together, as a bar: one target, a plate for each workout in its owner's color, and no
//  count beside anyone's name. Pure, so all of it is tested without a manager.
//

import Foundation

/// Where a challenge is for the reader, which decides what its screen shows.
enum ChallengeStage: Equatable {
    /// Waiting for the reader's yes or no, or ended without it: then how it went isn't theirs to read.
    case asked
    /// Everyone to the same number, most first.
    case race
    /// One number between everyone, under way or ended short of it.
    case together
    /// The bar is full.
    case filled

    static func of(_ challenge: ChallengeModel, progress: [String: Int], readerId: String?) -> ChallengeStage {
        if let readerId, challenge.asks(readerId) { return .asked }
        guard challenge.isTogether else { return .race }
        return SharedBar.together(challenge, progress: progress, readerId: readerId).isFull ? .filled : .together
    }
}

extension SharedBar {

    /// A plate for each workout counted so far. The server keeps how many each person did and not which came
    /// first, so the plates take turns: one from each person, then the next round.
    static func together(
        _ challenge: ChallengeModel, progress: [String: Int], names: [String: String] = [:], readerId: String?
    ) -> SharedBar {
        let hues = hues(for: (challenge.memberIds + (challenge.invitedIds ?? [])).filter { $0 != readerId })
        let people = challenge.memberIds.map { id in
            Person(
                id: id, name: names[id] ?? String(localized: "Someone"), goal: challenge.targetSessions,
                hue: id == readerId ? nil : hues[id], sessions: max(progress[id] ?? 0, 0)
            )
        }
        let rounds = people.map(\.sessions).max() ?? 0
        let plates = (0..<min(rounds, challenge.targetSessions)).flatMap { round in
            people.filter { $0.sessions > round }.map { Plate(id: "\($0.id)-\(round)", personId: $0.id, hue: $0.hue) }
        }
        var bar = SharedBar(people: people, plates: Array(plates.prefix(challenge.targetSessions)))
        bar.target = challenge.targetSessions
        // Someone asked has a color already, so that it is theirs when they join.
        bar.awayHues = hues.filter { id, _ in !challenge.memberIds.contains(id) }
        return bar
    }
}

enum TogetherMaths {

    /// What everyone's own weekly goals come to over that many days.
    static func goalsTotal(_ goals: [Int], days: Int) -> Int { goals.reduce(0, +) * max(days, 0) / 7 }

    /// How many more the reader would do for the bar to fill, if everyone else met their own goal. Nil where the
    /// others would fill it, or it would take more than one workout a day.
    static func moreFromReader(missing: Int, othersGoals: [Int], daysLeft: Int) -> Int? {
        let more = missing - goalsTotal(othersGoals, days: daysLeft)
        return more > 0 && more <= daysLeft ? more : nil
    }

    /// Whole days between the last workout that counted and the end.
    static func daysToSpare(lastCounted: Date?, endsAt: Date) -> Int {
        guard let lastCounted else { return 0 }
        return max(Int(endsAt.timeIntervalSince(lastCounted) / 86_400), 0)
    }
}
