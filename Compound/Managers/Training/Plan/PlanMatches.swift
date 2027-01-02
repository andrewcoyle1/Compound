//
//  PlanMatches.swift
//  Compound
//

import Foundation

/// What was done of one week of a plan, and what Apple Health has that could count toward it.
///
/// A done session stands for a planned one when it is the same sport on the same day, or on the day the planned one was moved
/// to. Its length doesn't have to match. Anything else is extra: it counts toward the week's minutes and stands for nothing.
struct PlanMatches: Equatable {

    /// A session of the week as it is shown: changed for how someone is, and on the day it was moved to.
    struct Planned: Equatable, Identifiable {
        /// Its place among the planned week's sessions, which is how a move, a skip or a done session names it.
        let index: Int
        let session: PlanSession
        let isMoved: Bool
        let isSkipped: Bool
        var done: CardioSession?

        var id: Int { index }
    }

    /// A swim, ride or run in Apple Health that isn't counted yet. It counts only once the person says so.
    struct Offer: Equatable, Identifiable {
        let activity: HealthActivity
        let sport: PlanSport
        let day: String
        /// The planned session it would stand for. Without one it is extra.
        let index: Int?

        var id: UUID { activity.id }
    }

    private(set) var planned: [Planned]
    private(set) var extra: [CardioSession] = []
    private(set) var offers: [Offer] = []

    /// Swimming, riding and running done this week, the extra included.
    var doneMinutes: Int {
        (planned.compactMap(\.done) + extra).reduce(0) { $0 + $1.minutes }
    }

    /// - Parameters:
    ///   - week: the week as the plan has it, not as `record` changes it.
    ///   - saved: done sessions of any week.
    ///   - activities: what Apple Health has, of any week.
    ///   - dayOf: the day something was done on, in the person's own calendar.
    init(
        week: PlanWeek,
        planId: String,
        record: PlanWeekRecord?,
        saved: [CardioSession],
        activities: [HealthActivity],
        dayOf: (Date) -> String = { $0.dayKey }
    ) {
        planned = week.shown(with: record)
        let days = week.monday...week.sunday
        let inWeek = saved.filter { days.contains($0.day) }.stablySorted(by: \.day)
        var others: [CardioSession] = []
        for session in inWeek where !claim(session, of: planId) { others.append(session) }
        let pairs = Self.pairs(
            of: others.map { Candidate(day: $0.day, sport: $0.kind.known, minutes: $0.minutes) },
            with: openPlanned
        )
        for (index, session) in others.enumerated() {
            if let place = pairs[index] { planned[place].done = session } else { extra.append(session) }
        }
        offers = offers(from: activities, days: days, saved: saved, dayOf: dayOf)
    }

    // MARK: - Saved sessions

    /// A session that was saved for a planned one stays with it, whatever day it was done.
    private mutating func claim(_ session: CardioSession, of planId: String) -> Bool {
        guard session.planId == planId, let index = session.plannedIndex,
              let place = planned.firstIndex(where: { $0.index == index && $0.done == nil && $0.session.kind != .lift }) else { return false }
        planned[place].done = session
        return true
    }

    private struct Candidate {
        let day: String
        let sport: PlanSport?
        let minutes: Int
    }

    private struct Pair {
        let item: Int
        let slot: Int
        let apart: Int
    }

    /// The planned sessions nothing was done for, by their place in `planned`.
    private var openPlanned: [Int: Candidate] {
        Dictionary(uniqueKeysWithValues: planned.enumerated().compactMap { place, planned in
            guard planned.done == nil, let sport = planned.session.kind.sport else { return nil }
            return (place, Candidate(day: planned.session.day, sport: sport, minutes: planned.session.minutes))
        })
    }

    /// Which of `slots` each of `items` stands for: the same sport on the same day, and where there are several, the nearest
    /// in length first.
    private static func pairs(of items: [Candidate], with slots: [Int: Candidate]) -> [Int: Int] {
        var all: [Pair] = []
        for (item, done) in items.enumerated() {
            for (slot, planned) in slots where planned.day == done.day && planned.sport == done.sport {
                all.append(Pair(item: item, slot: slot, apart: abs(planned.minutes - done.minutes)))
            }
        }
        var pairs: [Int: Int] = [:]
        var taken: Set<Int> = []
        for pair in all.sorted(by: { ($0.apart, $0.slot, $0.item) < ($1.apart, $1.slot, $1.item) })
        where pairs[pair.item] == nil && !taken.contains(pair.slot) {
            pairs[pair.item] = pair.slot
            taken.insert(pair.slot)
        }
        return pairs
    }

    // MARK: - Apple Health

    private func offers(
        from activities: [HealthActivity], days: ClosedRange<String>, saved: [CardioSession], dayOf: (Date) -> String
    ) -> [Offer] {
        let counted = Set(saved.compactMap(\.healthId))
        // One that two apps saved is offered once, and not at all when either copy counts already.
        let found = HealthActivityLog(activities: activities, workouts: []).entries.reversed()
            .filter { entry in !([entry.activity] + entry.copies).contains { counted.contains($0.id.uuidString) } }
            .compactMap { entry -> (activity: HealthActivity, done: Candidate)? in
                let day = dayOf(entry.activity.start)
                guard let sport = entry.activity.kind.sport, days.contains(day) else { return nil }
                return (entry.activity, Candidate(day: day, sport: sport, minutes: entry.activity.minutes))
            }
        // A session marked done by hand is most likely the one the watch recorded that day, so it isn't offered again.
        let byHand = saved.filter { $0.healthId == nil && days.contains($0.day) }
            .map { Candidate(day: $0.day, sport: $0.kind.known, minutes: $0.minutes) }
        let known = Self.pairs(of: found.map(\.done), with: Dictionary(uniqueKeysWithValues: byHand.enumerated().map { ($0, $1) }))
        let left = found.enumerated().filter { known[$0.offset] == nil }.map(\.element)
        let pairs = Self.pairs(of: left.map(\.done), with: openPlanned)
        return left.enumerated().compactMap { index, item in
            guard let sport = item.done.sport else { return nil }
            return Offer(activity: item.activity, sport: sport, day: item.done.day, index: pairs[index].map { planned[$0].index })
        }
    }
}

extension HealthActivity.Kind {
    /// Nil for a lift, which Compound logs itself.
    var sport: PlanSport? {
        switch self {
        case .run: .run
        case .ride: .ride
        case .swim: .swim
        case .lift: nil
        }
    }
}

extension HealthActivity {
    /// At least one, as its row in Past Workouts says.
    var minutes: Int { max(1, Int((duration / 60).rounded())) }
}

extension PlanWeek {

    /// The week as it is shown: changed for how someone is, with what was moved on its new day, in order of day. What a sore
    /// spot, an illness or days off take out is left out.
    func shown(with record: PlanWeekRecord?) -> [PlanMatches.Planned] {
        let health = record?.state.health ?? PlanHealth()
        let moves = Dictionary((record?.moved ?? []).map { ($0.index, $0.toDay) }) { $1 }
        return sessions.indices.compactMap { index -> PlanMatches.Planned? in
            // Each session is changed on its own, so its place in the planned week is known.
            guard var session = with([sessions[index]]).adjusted(for: health).week.sessions.first else { return nil }
            let isMoved = moves[index].map { $0 != session.day && (monday...sunday).contains($0) } ?? false
            if isMoved, let day = moves[index] { session.day = day }
            return PlanMatches.Planned(index: index, session: session, isMoved: isMoved, isSkipped: record?.skipped?.contains(index) ?? false)
        }
        .stablySorted(by: \.session.day)
    }
}

extension CardioSession {
    /// What counting an offer saves.
    init(_ offer: PlanMatches.Offer, id: String = UUID().uuidString, userId: String, planId: String, createdAt: Date = .now) {
        self.init(
            id: id,
            userId: userId,
            createdAt: createdAt,
            day: offer.day,
            kind: .known(offer.sport),
            minutes: offer.activity.minutes,
            distanceMeters: offer.activity.distanceMeters,
            climbedMeters: offer.activity.climbedMeters,
            heartRate: offer.activity.heartRate,
            source: .known(.health),
            healthId: offer.activity.id.uuidString,
            planId: offer.index == nil ? nil : planId,
            plannedIndex: offer.index
        )
    }
}
