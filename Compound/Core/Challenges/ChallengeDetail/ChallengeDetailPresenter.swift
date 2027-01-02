//
//  ChallengeDetailPresenter.swift
//  Compound
//

import SwiftUI

@Observable
@MainActor
class ChallengeDetailPresenter {
    let interactor: ChallengeDetailInteractor
    let router: ChallengeDetailRouter
    private let delegate: ChallengeDetailDelegate

    /// Members the reader does not follow, fetched on appear so the standings can name them.
    private(set) var fetchedUsers: [String: UserModel] = [:]
    var isAnswering = false
    private let defaults: UserDefaults
    /// Its plate spins the first time the end is seen.
    private(set) var isNew = false

    init(interactor: ChallengeDetailInteractor, router: ChallengeDetailRouter, delegate: ChallengeDetailDelegate, defaults: UserDefaults = .standard) {
        self.interactor = interactor
        self.router = router
        self.delegate = delegate
        self.defaults = defaults
    }

    /// The manager's copy once it has one — it carries member edits — else the one opened with.
    var challenge: ChallengeModel {
        interactor.challenges.first { $0.id == delegate.challenge.id }
            ?? interactor.challengeInvitations.first { $0.id == delegate.challenge.id }
            ?? delegate.challenge
    }

    var currentUserId: String? {
        interactor.currentUser?.userId
    }

    var knownUsers: [String: UserModel] {
        var users = fetchedUsers
        for user in interactor.followingUsers { users[user.userId] = user }
        if let reader = interactor.currentUser { users[reader.userId] = reader }
        return users
    }

    var standings: [ChallengeStandings.Entry] {
        ChallengeStandings.entries(
            for: challenge,
            progress: interactor.challengeProgress(challengeId: challenge.id),
            users: knownUsers
        )
    }

    var mySessions: Int {
        guard let currentUserId else { return 0 }
        return interactor.challengeProgress(challengeId: challenge.id)[currentUserId] ?? 0
    }

    var daysLeftText: String {
        let days = challenge.daysLeft(from: .now)
        switch days {
        case 0: return String(localized: "Ended")
        case 1: return String(localized: "1 day left")
        default: return String(localized: "\(days) days left")
        }
    }

    var isMember: Bool {
        guard let currentUserId else { return false }
        return challenge.memberIds.contains(currentUserId)
    }

    var isOver: Bool { challenge.daysLeft(from: .now) == 0 }

    /// Whether everyone met it, which is the only way a challenge is won.
    var allDone: Bool { !standings.isEmpty && standings.allSatisfy { $0.isComplete } }

    /// "You need 3 more in 5 days", or that it is done.
    var myNote: (title: String, detail: String)? {
        guard isMember, !isOver else { return nil }
        let days = challenge.daysLeft(from: .now)
        let missing = max(challenge.targetSessions - mySessions, 0)
        guard missing > 0 else {
            return (String(localized: "You did it"), String(localized: "Anything more is for you."))
        }
        let title = String(localized: "You need \(missing) more in \(days) days")
        // One workout a day is as much as counts on for anyone.
        return missing > days
            ? (title, String(localized: "That is more than one a day. Finish what you like; nothing is lost."))
            : (title, String(localized: "Each workout you finish counts by itself."))
    }

    /// How it ended: "All 3 did it", or how many of them.
    var ending: String {
        let done = standings.filter { $0.isComplete }.count
        // Nobody who was asked said yes.
        if standings.count == 1, allDone { return String(localized: "You did it") }
        return allDone ? String(localized: "All \(done) did it") : String(localized: "\(done) of \(standings.count) did it")
    }

    func onGoAgainPressed() {
        interactor.trackEvent(eventName: "ChallengeDetailView_GoAgain_Press", parameters: nil, type: .analytic)
        router.showCreateChallengeView()
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    /// A bar that was filled, or a race that is over: for everyone who trained in it, wherever they came.
    private var isFinished: Bool { isMember && mySessions > 0 && (challenge.isTogether ? stage == .filled : isOver) }

    private func celebrateEnd() {
        guard isFinished, WinsTold(defaults: defaults).isFirst("challenge_\(challenge.id)") else { return }
        isNew = true
        interactor.celebrate(.challengeFinished)
    }

    func loadStandings() async {
        // Only those in it may read how it is going.
        if isMember { await refreshProgress() }
        celebrateEnd()
        let missing = (challenge.memberIds + (challenge.invitedIds ?? [])).filter { knownUsers[$0] == nil }
        for userId in missing {
            // Silent: an unfetchable member stays "Member".
            do {
                fetchedUsers[userId] = try await interactor.getUser(userId: userId)
            } catch {
                interactor.trackEvent(event: Event.loadMemberFail(error: error))
            }
        }
    }

    /// Silent: what is already on screen stays put if it fails.
    @discardableResult
    func refreshProgress() async -> Bool {
        do {
            try await interactor.refreshChallengeProgress(challengeId: challenge.id)
            return true
        } catch {
            interactor.trackEvent(event: Event.refreshProgressFail(error: error))
            return false
        }
    }

    func onMemberPressed(_ entry: ChallengeStandings.Entry) {
        guard let user = knownUsers[entry.userId] else { return }
        router.showSocialProfileView(delegate: SocialProfileDelegate(user: user))
    }

    func onLeavePressed() {
        let title = challenge.title
        router.showAlert(
            title: String(localized: "Leave \(title)?"),
            subtitle: String(localized: "Your progress will no longer count."),
            buttons: {
                AnyView(VStack {
                    Button("Leave", role: .destructive) { self.leave() }
                    Button("Cancel", role: .cancel) { }
                })
            }
        )
    }

    func leave() {
        interactor.trackEvent(event: Event.leaveStart)
        Task {
            do {
                try await interactor.leaveChallenge(id: challenge.id)
                interactor.trackEvent(event: Event.leaveSuccess)
                router.dismissScreen()
            } catch {
                interactor.trackEvent(event: Event.leaveFail(error: error))
                router.showSimpleAlert(title: String(localized: "Unable to Leave"), subtitle: String(localized: "Please try again."))
            }
        }
    }
}

extension ChallengeDetailPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case leaveStart
        case leaveSuccess
        case leaveFail(error: Error)
        case refreshProgressFail(error: Error)
        case loadMemberFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear:     return "ChallengeDetailView_Appear"
            case .onDisappear:  return "ChallengeDetailView_Disappear"
            case .leaveStart:   return "ChallengeDetailView_Leave_Start"
            case .leaveSuccess: return "ChallengeDetailView_Leave_Success"
            case .leaveFail:    return "ChallengeDetailView_Leave_Fail"
            case .refreshProgressFail: return "ChallengeDetailView_RefreshProgress_Fail"
            case .loadMemberFail: return "ChallengeDetailView_LoadMember_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .leaveFail(let error), .refreshProgressFail(let error), .loadMemberFail(let error): return error.eventParameters
            default: return nil
            }
        }

        var type: LogType {
            switch self {
            case .leaveFail: return .severe
            case .refreshProgressFail, .loadMemberFail: return .warning
            default: return .analytic
            }
        }
    }
}
