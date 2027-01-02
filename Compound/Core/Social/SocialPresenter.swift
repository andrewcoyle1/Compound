import SwiftUI

@Observable
@MainActor
class SocialPresenter {
    
    let interactor: SocialInteractor
    let router: SocialRouter

    var activityNotifications: [ActivityNotificationModel] {
        interactor.activityNotifications
    }

    /// The bell's badge: unread activity plus follow requests waiting on an answer, matching the tab.
    var bellBadgeCount: Int {
        NotificationGrouping.unreadGroupCount(activityNotifications) + interactor.incomingFollowRequests.count
    }
    
    var userImageUrl: String? {
        interactor.userImageUrl
    }

    /// Who the user has nudged today. Held here rather than read through the interactor on every
    /// render because the log lives in UserDefaults, which the view cannot observe; refreshed on
    /// each appearance so it rolls over with the day.
    private(set) var nudgedUserIds: Set<String> = []

    /// Whose last workout is on the card, once a face has been tapped.
    var pickedPersonId: String?

    /// The group in place of the reader's own bar, and the face tapped in it.
    var pickedGroupId: String?
    var pickedGroupPersonId: String?
    /// Members of a group the reader doesn't follow.
    var groupUsers: [String: UserModel] = [:]

    /// The answer just given to who sees the workouts, until the profile carries it.
    private var pickedPrivacy: Bool?

    /// The workouts on the card, kept so that a cheer shows before it is stored.
    @ObservationIgnored var workoutCards: [String: WorkoutSessionRowPresenter] = [:]

    /// The circle strip: everyone the user follows plus the user, trained-today first, then by
    /// name. Empty — and so hidden — when the user follows nobody, since a strip of one is just
    /// the user's own face. A blocked account is left out for the same reason as in the feed.
    var circleMembers: [CircleMember] {
        guard let reader = interactor.currentUser else { return [] }
        let followed = interactor.followingUsers.filter { !reader.hasBlocked($0.userId) && $0.userId != reader.userId }
        guard !followed.isEmpty else { return [] }

        let trainedIds = Set(
            (interactor.workoutSessions + interactor.followingWorkoutSessions)
                .filter { session in
                    guard let endedAt = session.endedAt else { return false }
                    return !session.isRestDay && session.deletedAt == nil && Calendar.current.isDateInToday(endedAt)
                }
                .map(\.authorId)
        )
        return ([reader] + followed)
            .map { user in
                let trained = trainedIds.contains(user.userId)
                let followsBack = user.userId != reader.userId && user.follows(reader.userId)
                let away = user.userId == reader.userId ? interactor.breakUntil : interactor.friendAwayUntil(user.userId)
                return CircleMember(
                    user: user,
                    trainedToday: trained,
                    canNudge: !trained && followsBack && away == nil && !nudgedUserIds.contains(user.userId),
                    followsBack: followsBack,
                    awayUntil: away
                )
            }
            .map { withWeeklyProgress($0, readerId: reader.userId) }
            .sorted { lhs, rhs in
                if lhs.trainedToday != rhs.trainedToday { return lhs.trainedToday }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
    }

    /// Greys the button out at once so a second tap cannot send a second nudge, and gives it back
    /// if the write fails.
    func onNudgePressed(_ member: CircleMember) {
        let userId = member.user.userId
        guard member.canNudge, !nudgedUserIds.contains(userId) else { return }
        interactor.trackEvent(event: Event.nudgePressed)
        interactor.playHaptic(option: .light)
        nudgedUserIds.insert(userId)
        interactor.trackEvent(event: Event.nudgeStart)
        Task {
            do {
                try await interactor.nudgeUser(userId: userId)
                interactor.trackEvent(event: Event.nudgeSuccess)
            } catch {
                interactor.trackEvent(event: Event.nudgeFail(error: error))
                nudgedUserIds.remove(userId)
                router.showSimpleAlert(title: String(localized: "Unable to nudge \(member.name)"), subtitle: String(localized: "Please try again."))
            }
        }
    }

    /// A push tap about a session, relayed by the tab bar once it has selected this tab. Best
    /// effort: if the session cannot be fetched the user is simply left on the Dashboard.
    func onOpenWorkoutSessionNotificationReceived(_ notification: Notification) {
        guard
            let userInfo = notification.userInfo,
            case .session(let id, let authorId, let openComments)? = DeepLink(pushUserInfo: userInfo)
        else { return }
        Task {
            // Silent: best-effort push tap-through, documented above.
            let session: WorkoutSessionModel
            do {
                session = try await interactor.fetchWorkoutSession(id: id, authorId: authorId)
            } catch {
                interactor.trackEvent(event: Event.openSessionNotificationFail(error: error))
                return
            }
            let delegate = WorkoutSessionDetailDelegate(workoutSession: session)
            if openComments {
                router.showWorkoutSessionThread(delegate: delegate)
            } else {
                router.showWorkoutSessionDetailView(delegate: delegate)
            }
        }
    }

    /// A push tap about a person, something shared, a challenge or a group. Best effort, as above.
    func onOpenFriendsItemReceived(_ notification: Notification) {
        guard let userInfo = notification.userInfo, let link = DeepLink(pushUserInfo: userInfo) else { return }
        Task {
            do {
                try await open(link)
            } catch {
                interactor.trackEvent(event: Event.openSessionNotificationFail(error: error))
            }
        }
    }

    private func open(_ link: DeepLink) async throws {
        switch link {
        case .person(let id):
            router.showSocialProfileView(delegate: SocialProfileDelegate(user: try await interactor.getUser(userId: id)))
        case .share(let id, let senderId):
            let share = try await interactor.fetchShare(id: id)
            let sender = try? await interactor.getUser(userId: senderId)
            router.showSharedItemView(delegate: SharedItemDelegate(
                share: share, senderName: sender?.fullNameCalculated ?? String(localized: "Someone")
            ))
        case .challenge(let id):
            router.showChallengeDetailView(delegate: ChallengeDetailDelegate(challenge: try await interactor.fetchChallenge(id: id)))
        case .group(let id):
            try await open(groupId: id)
        default: break
        }
    }

    func author(for session: WorkoutSessionModel) -> UserModel? {
        if let user = interactor.currentUser, session.authorId == user.userId {
            return user
        }
        return interactor.followingUsers.first { $0.userId == session.authorId }
    }

    init(interactor: SocialInteractor, router: SocialRouter) {
        self.interactor = interactor
        self.router = router
    }

    func onViewAppear(delegate: SocialDelegate) {
        interactor.trackScreenEvent(event: Event.onAppear(delegate: delegate))
        nudgedUserIds = interactor.nudgedUserIdsToday
    }
    
    func onViewDisappear(delegate: SocialDelegate) {
        interactor.trackEvent(event: Event.onDisappear(delegate: delegate))
    }
    
    func onProfilePressed(transitionId: String, namespace: Namespace.ID) {
        router.showProfileViewZoom(transitionId: transitionId, namespace: namespace)
    }

    func onPushNotificationsPressed() {
        router.showNotificationsView()
    }
    
    func loadStatuses() async { await interactor.refreshFriendStatuses() }

    func loadNotifications() async {
        // Silent: background refresh of the unread badge.
        do {
            try await interactor.fetchActivityNotifications()
        } catch {
            interactor.trackEvent(event: Event.loadNotificationsFail(error: error))
        }
    }

}

extension SocialPresenter {
    
    enum Event: LoggableEvent {
        case onAppear(delegate: SocialDelegate)
        case onDisappear(delegate: SocialDelegate)
        case circleMemberPressed
        case nudgePressed
        case nudgeStart
        case nudgeSuccess
        case nudgeFail(error: Error)
        case openSessionNotificationFail(error: Error)
        case loadNotificationsFail(error: Error)
        case loadChallengesFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear:                     return "SocialView_Appear"
            case .onDisappear:                  return "SocialView_Disappear"
            case .circleMemberPressed:          return "SocialView_CircleMember_Press"
            case .nudgePressed:                 return "SocialView_Nudge_Press"
            case .nudgeStart:                   return "SocialView_Nudge_Start"
            case .nudgeSuccess:                 return "SocialView_Nudge_Success"
            case .nudgeFail:                    return "SocialView_Nudge_Fail"
            case .openSessionNotificationFail:  return "SocialView_OpenSessionNotification_Fail"
            case .loadNotificationsFail:        return "SocialView_LoadNotifications_Fail"
            case .loadChallengesFail:           return "SocialView_LoadChallenges_Fail"
            }
        }
        
        var parameters: [String: Any]? {
            switch self {
            case .onAppear(delegate: let delegate), .onDisappear(delegate: let delegate):
                return delegate.eventParameters
            case .nudgeFail(error: let error), .openSessionNotificationFail(error: let error),
                 .loadNotificationsFail(error: let error),
                 .loadChallengesFail(error: let error):
                return error.eventParameters
            default:
                return nil
            }
        }
        
        var type: LogType {
            switch self {
            case .nudgeFail:
                return .severe
            case .openSessionNotificationFail, .loadNotificationsFail, .loadChallengesFail:
                return .warning
            default:
                return .analytic
            }
        }
    }

}

// MARK: - Usernames

extension SocialPresenter {

    /// Drives the "pick a username" banner. The banner itself remembers being dismissed.
    var needsUsername: Bool {
        guard let user = interactor.currentUser else { return false }
        return user.username == nil
    }

    func onPickUsernamePressed() {
        interactor.trackEvent(eventName: "SocialView_PickUsername_Press", parameters: [:], type: .analytic)
        router.showEditUsernameView()
    }
}

// MARK: - Who sees the workouts

extension SocialPresenter {

    /// A new account starts private. One from before that has nothing stored, which everyone reads as
    /// public, so Social asks until either answer is given; picking "Anyone" stores that.
    var asksWhoSees: Bool {
        guard let user = interactor.currentUser else { return false }
        return user.isPrivate == nil && pickedPrivacy == nil
    }

    func onWhoSeesPicked(isPrivate: Bool) {
        guard asksWhoSees else { return }
        pickedPrivacy = isPrivate
        interactor.playHaptic(option: .success)
        interactor.trackEvent(eventName: "SocialView_WhoSees_Pick", parameters: ["is_private": isPrivate], type: .analytic)
        Task {
            do {
                try await interactor.updatePrivacy(isPrivate: isPrivate)
            } catch {
                interactor.trackEvent(eventName: "SocialView_WhoSees_Fail", parameters: error.eventParameters, type: .severe)
                pickedPrivacy = nil
                router.showAlert(title: String(localized: "Unable to Change Privacy"), error: error)
            }
        }
    }
}

// MARK: - CircleGoals

extension SocialPresenter {

    var circleSessions: [WorkoutSessionModel] {
        interactor.workoutSessions + interactor.followingWorkoutSessions
    }

    /// Adds the week's ring to a face.
    func withWeeklyProgress(_ member: CircleMember, readerId: String, now: Date = .now) -> CircleMember {
        var member = member
        member.sessionsThisWeek = CircleWeek.sessionCount(of: member.user.userId, inWeekOf: now, sessions: circleSessions)
        member.weeklyGoal = CircleWeek.goal(for: member.user)
        member.isCurrentUser = member.user.userId == readerId
        return member
    }

    /// The strip offers "Set goal" until the user has picked one.
    var showsWeeklyGoalPrompt: Bool {
        interactor.currentUser != nil && interactor.currentUser?.weeklySessionGoal == nil
    }

    func onSetWeeklyGoalPressed() {
        interactor.trackEvent(eventName: "SocialView_SetWeeklyGoal_Press", parameters: nil, type: .analytic)
        router.showWeeklyGoalView()
    }

}

// MARK: - Challenges

extension SocialPresenter {

    struct ChallengeCard: Identifiable {
        let challenge: ChallengeModel
        let daysLeft: Int
        let mySessions: Int
        /// The reader's own in a race, and everyone's where there is one target.
        let done: Int
        let topThree: [ChallengeStandings.Entry]

        var id: String { challenge.id }
    }

    /// Running challenges first, soonest to end first; ended ones are left to the detail screen.
    var challengeCards: [ChallengeCard] {
        let now = Date()
        var users: [String: UserModel] = [:]
        for user in interactor.followingUsers { users[user.userId] = user }
        if let reader = interactor.currentUser { users[reader.userId] = reader }
        let readerId = interactor.currentUser?.userId

        return interactor.challenges
            .filter { $0.endsAt > now }
            .map { challenge in
                let progress = interactor.challengeProgress(challengeId: challenge.id)
                return ChallengeCard(
                    challenge: challenge,
                    daysLeft: challenge.daysLeft(from: now),
                    mySessions: readerId.flatMap { progress[$0] } ?? 0,
                    done: challenge.isTogether
                        ? SharedBar.together(challenge, progress: progress, readerId: readerId).plates.count
                        : readerId.flatMap { progress[$0] } ?? 0,
                    topThree: Array(ChallengeStandings.entries(for: challenge, progress: progress, users: users).prefix(3))
                )
            }
    }

    /// Shown once there is a circle to challenge, or a challenge someone else started.
    var showsChallengesSection: Bool {
        !challengeCards.isEmpty || !circleMembers.isEmpty || !invitations.isEmpty || !groupInvitations.isEmpty
    }

    /// Challenges waiting for the reader's yes or no.
    var invitations: [ChallengeModel] { interactor.challengeInvitations }

    func askedBy(_ ownerId: String) -> String {
        let name = interactor.followingUsers.first { $0.userId == ownerId }?.firstNameCalculated ?? String(localized: "Someone")
        return String(localized: "\(name) asks you to join")
    }

    func onInvitationPressed(_ challenge: ChallengeModel) {
        interactor.trackEvent(eventName: "SocialView_Invitation_Press", parameters: nil, type: .analytic)
        router.showChallengeDetailView(delegate: ChallengeDetailDelegate(challenge: challenge))
    }

    func loadChallenges() async {
        // Silent: background refresh; the section keeps what it had.
        do {
            try await interactor.refreshChallenges()
        } catch {
            interactor.trackEvent(event: Event.loadChallengesFail(error: error))
        }
    }

    func onChallengePressed(_ card: ChallengeCard) {
        interactor.trackEvent(eventName: "SocialView_Challenge_Press", parameters: nil, type: .analytic)
        router.showChallengeDetailView(delegate: ChallengeDetailDelegate(challenge: card.challenge))
    }

    func onCreateChallengePressed() {
        interactor.trackEvent(eventName: "SocialView_CreateChallenge_Press", parameters: nil, type: .analytic)
        router.showCreateChallengeView()
    }
}

// MARK: - Invites

extension SocialPresenter {
    /// A `compound://join/<code>` link, relayed by the tab bar once it has selected this tab.
    func onAcceptInviteNotificationReceived(_ notification: Notification) {
        guard let code = notification.userInfo?["code"] as? String else { return }
        InviteAcceptFlow(interactor: interactor, router: router).ask(code: code)
    }
}

// MARK: - FeedLoading

extension SocialPresenter {
    /// Loading plates rather than a bar for one until the following feed has answered once: the
    /// user's own sessions arrive first, so no workouts before then only means "not loaded".
    var isFeedLoading: Bool {
        circleSessions.isEmpty && !interactor.hasLoadedFollowingSessions
    }
}
