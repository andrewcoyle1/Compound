//
//  SharedBar.swift
//  Compound
//
//  The bar everyone loads together: a plate for each workout of the week, counted against each person's own
//  goal. Never kilos, and nobody is ranked. Pure, so all of it is tested without a manager.
//

import Foundation

struct SharedBar: Equatable {

    /// How many people go on one bar. Compound's own choice: with more, the plates are too thin to tell apart.
    static let mostPeople = 8

    struct Person: Identifiable, Equatable {
        let id: String
        let name: String
        let goal: Int
        /// Which of `Color.friends` is theirs; nil for the reader, whose plates are the accent.
        let hue: Int?
        /// The week's workouts, all of them, over the goal or not.
        let sessions: Int

        /// Past their own goal nothing more counts, so nobody can fill the bar for someone else.
        var counted: Int { min(sessions, goal) }
        var isDone: Bool { sessions >= goal }
        var fraction: Double { CircleWeek.progress(sessions: sessions, goal: goal) }
    }

    struct Plate: Identifiable, Equatable {
        /// The workout's id.
        let id: String
        let personId: String
        let hue: Int?
    }

    let people: [Person]
    /// In the order they were earned; the first goes on next to the collar.
    let plates: [Plate]
    /// The color of each friend on a break, who has no plates here, so that it stays theirs.
    var awayHues: [String: Int] = [:]
    var isReaderAway = false
    /// One number between everyone, in a challenge done together, in place of each person's own goal.
    var target: Int?

    func hue(of id: String) -> Int? { people.first { $0.id == id }?.hue ?? awayHues[id] }

    var total: Int { target ?? people.reduce(0) { $0 + $1.goal } }
    var missing: Int { max(total - plates.count, 0) }
    var isFull: Bool {
        guard let target else { return !people.isEmpty && people.allSatisfy { $0.isDone } }
        return plates.count >= target
    }
    var isEmpty: Bool { plates.isEmpty }

    /// - Parameters:
    ///   - users: everyone on the bar, the reader included.
    ///   - away: those of them on a break. They and their goals are left off it.
    static func make(
        users: [UserModel],
        readerId: String,
        sessions: [WorkoutSessionModel],
        away: Set<String> = [],
        inWeekOf date: Date,
        calendar: Calendar = .current
    ) -> SharedBar {
        let hues = hues(for: users.map(\.userId).filter { $0 != readerId })
        var earned: [(plate: Plate, date: Date)] = []
        let people = users.filter { !away.contains($0.userId) }.map { user in
            let hue = user.userId == readerId ? nil : hues[user.userId]
            let goal = CircleWeek.goal(for: user)
            // One kept private is on its author's own week, and not on the bar friends share.
            let done = WorkoutSessionHighlights.sessions(of: user.userId, inWeekOf: date, history: sessions, calendar: calendar)
                .filter { $0.isKeptPrivate != true }
                .sorted { $0.dateCreated < $1.dateCreated }
            earned += done.prefix(goal).map { session in
                (plate: Plate(id: session.id, personId: user.userId, hue: hue), date: session.dateCreated)
            }
            return Person(
                id: user.userId,
                name: user.firstNameCalculated ?? user.commonNameCalculated ?? String(localized: "Unknown"),
                goal: goal,
                hue: hue,
                sessions: done.count
            )
        }
        return SharedBar(
            people: people,
            plates: earned.sorted { $0.date < $1.date }.map(\.plate),
            awayHues: hues.filter { away.contains($0.key) },
            isReaderAway: away.contains(readerId)
        )
    }

    /// The people `reader` follows who follow back: nobody is on a bar without having agreed to it.
    static func whoFollowBack(_ reader: UserModel, among following: [UserModel]) -> [UserModel] {
        following.filter { $0.userId != reader.userId && !reader.hasBlocked($0.userId) && $0.follows(reader.userId) }
    }

    /// The friends on the bar: the ones the reader chose, else the ones who trained last. Never someone muted.
    static func friends(from everyone: [UserModel], settings: PrivateUserSettings, sessions: [WorkoutSessionModel]) -> [UserModel] {
        let heard = everyone.filter { !settings.hasMuted($0.userId) }
        let picked = Set(settings.barUserIds ?? [])
        let chosen = heard.filter { picked.contains($0.userId) }
        return closest(chosen.isEmpty ? heard : chosen, sessions: sessions)
    }

    /// The friends on the bar, when there are more than fit: those who trained last. The others keep their
    /// place in "Your People".
    static func closest(_ friends: [UserModel], sessions: [WorkoutSessionModel], most: Int = mostPeople - 1) -> [UserModel] {
        guard friends.count > most else { return friends }
        var last: [String: Date] = [:]
        for session in sessions where session.isFinishedWorkout {
            last[session.authorId] = max(last[session.authorId] ?? .distantPast, session.dateCreated)
        }
        let kept = Set(
            friends
                .sorted { (last[$0.userId] ?? .distantPast, $0.userId) > (last[$1.userId] ?? .distantPast, $1.userId) }
                .prefix(most)
                .map(\.userId)
        )
        return friends.filter { kept.contains($0.userId) }
    }

    /// Someone's color off the bar, where it may be another person's too.
    static func hue(for id: String, count: Int = mostPeople - 1) -> Int {
        // Not `hashValue`, which is different at every launch.
        id.utf8.reduce(5381) { ($0 &* 33 &+ Int($1)) & 0xFFFF_FFFF } % count
    }

    /// A color for each friend that stays theirs from day to day, and that no two on one bar share.
    static func hues(for ids: [String], count: Int = mostPeople - 1) -> [String: Int] {
        var taken = Set<Int>()
        var hues: [String: Int] = [:]
        for id in ids.sorted() {
            let start = hue(for: id, count: count)
            let free = (0..<count).map { (start + $0) % count }.first { !taken.contains($0) } ?? start
            taken.insert(free)
            hues[id] = free
        }
        return hues
    }
}
