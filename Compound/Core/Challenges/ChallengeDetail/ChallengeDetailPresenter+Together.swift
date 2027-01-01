//
//  ChallengeDetailPresenter+Together.swift
//  Compound
//
//  Being asked into a challenge, and one done together.
//

import SwiftUI

extension ChallengeDetailPresenter {

    var stage: ChallengeStage {
        ChallengeStage.of(challenge, progress: progress, readerId: currentUserId)
    }

    private var progress: [String: Int] { interactor.challengeProgress(challengeId: challenge.id) }

    var bar: SharedBar {
        SharedBar.together(challenge, progress: progress, names: knownUsers.mapValues { Self.firstName($0) }, readerId: currentUserId)
    }

    nonisolated static func firstName(_ user: UserModel?) -> String {
        user?.firstNameCalculated ?? user?.commonNameCalculated ?? String(localized: "Someone")
    }

    /// Whoever is in it, the reader last, then those who haven't answered.
    var people: [BarPerson] {
        let bar = bar
        func person(_ id: String, isWaiting: Bool) -> BarPerson {
            let user = knownUsers[id]
            return BarPerson(
                id: id, name: id == currentUserId ? String(localized: "You") : Self.firstName(user),
                imageUrl: user?.profileImageNameCalculated, hue: bar.hue(of: id), isReader: id == currentUserId, isWaiting: isWaiting
            )
        }
        let others = challenge.memberIds.filter { $0 != currentUserId }
        let reader = challenge.memberIds.filter { $0 == currentUserId }
        return (others + reader).map { person($0, isWaiting: false) } + waitingIds.map { person($0, isWaiting: true) }
    }

    private var waitingIds: [String] {
        (challenge.invitedIds ?? []).filter { !challenge.memberIds.contains($0) && $0 != currentUserId }
    }

    private func names(_ ids: [String]) -> String { CircleWords.list(ids.map { Self.firstName(knownUsers[$0]) }) }

    // MARK: - Asked

    var owner: UserModel? { knownUsers[challenge.ownerId] }
    var ownerName: String { Self.firstName(owner) }

    var askedTitle: String { String(localized: "\(ownerName) asks you to join") }

    /// "24 workouts together, in 2 weeks."
    var askedDetail: String {
        let length = CreateChallengePresenter.lengthText(challenge.lengthInDays)
        return challenge.isTogether
            ? String(localized: "\(challenge.targetSessions) workouts together, in \(length).")
            : String(localized: "A race to \(challenge.targetSessions) workouts each, in \(length).")
    }

    /// Who is in it besides the one who asks, and who hasn't said.
    var askedCompany: (title: String, detail: String?) {
        let joined = challenge.memberIds.filter { $0 != challenge.ownerId && $0 != currentUserId }
        let title = joined.isEmpty
            ? String(localized: "With \(ownerName)")
            : String(localized: "With \(names(joined)), who said yes")
        return (title, waitingText)
    }

    var startsAndEnds: String { String(localized: "You start when you join, and it ends \(CircleWords.date(challenge.endsAt))") }

    private var waitingText: String? {
        switch waitingIds.count {
        case 0: nil
        case 1: String(localized: "\(names(waitingIds)) hasn’t answered yet.")
        default: String(localized: "\(names(waitingIds)) haven’t answered yet.")
        }
    }

    func onJoinPressed() {
        guard !isAnswering else { return }
        isAnswering = true
        interactor.trackEvent(eventName: "ChallengeDetailView_Join_Press", parameters: nil, type: .analytic)
        Task {
            defer { isAnswering = false }
            do {
                try await interactor.joinChallenge(challenge)
                interactor.playHaptic(option: .success)
            } catch {
                interactor.trackEvent(eventName: "ChallengeDetailView_Join_Fail", parameters: error.eventParameters, type: .severe)
                router.showAlert(title: String(localized: "Unable to Join"), error: error)
                return
            }
            await loadAfterJoining()
        }
    }

    /// How it is going can be read only once the yes has reached the server.
    func loadAfterJoining(waits: [Duration] = [.seconds(1), .seconds(2), .seconds(4)]) async {
        for wait in waits {
            try? await Task.sleep(for: wait)
            if Task.isCancelled { return }
            if await refreshProgress() { return }
        }
    }

    func onNotNowPressed() {
        interactor.trackEvent(eventName: "ChallengeDetailView_NotNow_Press", parameters: nil, type: .analytic)
        Task {
            do {
                try await interactor.declineInvitation(id: challenge.id)
            } catch {
                interactor.trackEvent(eventName: "ChallengeDetailView_NotNow_Fail", parameters: error.eventParameters, type: .warning)
            }
            router.dismissScreen()
        }
    }

    // MARK: - Under way

    /// "5 days left. 10 to go, between 3 of you."
    var standing: String {
        guard !isOver else { return String(localized: "Ended \(CircleWords.date(challenge.endsAt))") }
        let missing = bar.missing
        let count = challenge.memberIds.count
        let left = count > 1
            ? String(localized: "\(missing) to go, between \(count) of you.")
            : String(localized: "\(missing) to go") + "."
        return daysLeftText + ". " + left
    }

    /// Somebody asked who hasn't said yes: nothing waits for them.
    var waitingNote: (title: String, detail: String)? {
        guard !isOver, let title = waitingText else { return nil }
        return (String(title.dropLast()), String(localized: "It has started without waiting. A late yes counts from that day."))
    }

    /// "3 more from you would do it", when everyone else meets the goal they set themselves.
    var reachNote: (title: String, detail: String)? {
        let others = challenge.memberIds.filter { $0 != currentUserId }
        let known = others.compactMap { knownUsers[$0] }
        guard isMember, !isOver, known.count == others.count else { return nil }
        let days = challenge.daysLeft(from: .now)
        guard let more = TogetherMaths.moreFromReader(missing: bar.missing, othersGoals: known.map { CircleWeek.goal(for: $0) }, daysLeft: days) else {
            return nil
        }
        let detail = switch others.count {
        case 0: String(localized: "Each workout you finish counts by itself.")
        case 1: String(localized: "If \(names(others)) meets their own weekly goal.")
        default: String(localized: "If \(names(others)) meet their own weekly goals.")
        }
        return (String(localized: "\(more) more from you would do it"), detail)
    }

    /// It ran out before the bar was full.
    var shortNote: String { String(localized: "\(bar.plates.count) of \(bar.total), together") }

    // MARK: - Done

    /// "Maya, Priya and you, with a day to spare."
    var filledBy: String {
        let others = challenge.memberIds.filter { $0 != currentUserId }.map { Self.firstName(knownUsers[$0]) }
        let everyone = CircleWords.list(others + (isMember ? [others.isEmpty ? String(localized: "You") : String(localized: "you")] : []))
        let days = TogetherMaths.daysToSpare(
            lastCounted: interactor.challengeLastCountedAt(challengeId: challenge.id), endsAt: challenge.endsAt
        )
        return days > 0 ? String(localized: "\(everyone), with \(days) days to spare.") : everyone + "."
    }

    func onSharePressed() {
        interactor.trackEvent(eventName: "ChallengeDetailView_Share_Press", parameters: nil, type: .analytic)
        router.showShareSheet(items: [String(localized: "We filled the bar: \(challenge.targetSessions) workouts, together.")])
    }

    func onPersonPressed(_ person: BarPerson) {
        guard !person.isReader, let user = knownUsers[person.id] else { return }
        router.showSocialProfileView(delegate: SocialProfileDelegate(user: user))
    }
}
