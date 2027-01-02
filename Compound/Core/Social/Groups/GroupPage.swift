//
//  GroupPage.swift
//  Compound
//
//  A group's week, worked out from what each member tells the others. Pure, so all of it is tested without a
//  manager.
//

import Foundation

struct GroupPage {
    let group: FriendGroup
    let bar: SharedBar
    /// Members, the reader last, then whoever hasn't answered.
    let people: [BarPerson]
    let picked: Card?

    /// Who is picked, and how their week is going.
    struct Card: Equatable {
        let person: BarPerson
        /// Nil with nothing trained this week.
        let lastTrained: Date?
        let count: Int
        let goal: Int
    }

    static func make(
        group: FriendGroup, weeks: [String: GroupWeek], users: [String: UserModel], readerId: String,
        away: Set<String> = [], pickedId: String?, now: Date = .now, calendar: Calendar = .current
    ) -> GroupPage {
        let hues = SharedBar.hues(for: (group.memberIds + group.invitedIds).filter { $0 != readerId })
        func person(_ id: String, isWaiting: Bool = false, week: String? = nil) -> BarPerson {
            let user = users[id]
            return BarPerson(
                id: id, name: id == readerId ? String(localized: "You") : ChallengeDetailPresenter.firstName(user),
                imageUrl: user?.profileImageNameCalculated, hue: id == readerId ? nil : hues[id], isReader: id == readerId,
                isWaiting: isWaiting, week: week
            )
        }
        var earned: [(plate: SharedBar.Plate, date: Date)] = []
        var cards: [Card] = []
        let ordered = group.memberIds.filter { $0 != readerId } + group.memberIds.filter { $0 == readerId }
        for id in ordered {
            let goal = weeks[id]?.goal ?? users[id].map { CircleWeek.goal(for: $0) } ?? CircleWeek.defaultGoal
            let trained = away.contains(id) ? [] : weeks[id]?.trained(inWeekOf: now, calendar: calendar) ?? []
            let hue = id == readerId ? nil : hues[id]
            earned += trained.prefix(goal).enumerated().map { index, date in
                (plate: SharedBar.Plate(id: "\(id)-\(index)", personId: id, hue: hue), date: date)
            }
            cards.append(Card(
                person: person(id, week: away.contains(id) ? nil : String(localized: "\(trained.count) of \(goal)")),
                lastTrained: trained.last, count: trained.count, goal: goal
            ))
        }
        let here = cards.filter { !away.contains($0.person.id) }
        let bar = SharedBar(
            people: here.map { SharedBar.Person(id: $0.person.id, name: $0.person.name, goal: $0.goal, hue: $0.person.hue, sessions: $0.count) },
            plates: earned.sorted { $0.date < $1.date }.map(\.plate),
            awayHues: hues.filter { id, _ in away.contains(id) },
            isReaderAway: away.contains(readerId)
        )
        // The one picked, else whoever trained last, and the reader only when nobody else has.
        let latest = here.filter { !$0.person.isReader && $0.lastTrained != nil }
            .max { ($0.lastTrained ?? .distantPast) < ($1.lastTrained ?? .distantPast) }
        return GroupPage(
            group: group, bar: bar,
            people: cards.map(\.person) + group.invitedIds.filter { !group.memberIds.contains($0) }.map { person($0, isWaiting: true) },
            picked: cards.first { $0.person.id == pickedId } ?? latest ?? cards.last
        )
    }
}
