import SwiftUI

@Observable
@MainActor
class SocialProfilePresenter {

    let interactor: SocialProfileInteractor
    let router: SocialProfileRouter
    /// The reader took their follow away on this screen; the copy it opened with still has it.
    var isRemoved = false
    let reportFlow: ReportFlow
    private let followFlow: FollowFlow

    private var profileUser: UserModel?
    var followers: [UserModel] = []
    private var fetchedSessions: [WorkoutSessionModel] = []

    /// The profile as shown. The reader's own reads live off `currentUser`, so the header changes
    /// when Edit Profile saves rather than showing the copy the screen opened with.
    var user: UserModel? {
        isOwnProfile ? interactor.currentUser ?? profileUser : profileUser
    }

    var followersCount: Int { followers.count }

    var followingCount: Int {
        profileUser?.followingIds?.count ?? 0
    }

    /// Follow, Following or Requested, read live off the reader's own document and sent requests so
    /// the button flips when the write lands rather than from a local copy.
    var followState: FollowState {
        guard let profileUser else { return .follow }
        return followFlow.state(for: profileUser)
    }

    var isFollowing: Bool {
        followState == .following
    }

    /// Instagram's "Follows you": the profile's own following list names the reader.
    var followsYou: Bool {
        guard let profileUser, !isOwnProfile, !isRemoved, let readerId = interactor.currentUser?.userId else { return false }
        return profileUser.followingIds?.contains(readerId) ?? false
    }

    /// The reader's own profile has no follow button.
    var isOwnProfile: Bool {
        profileUser?.userId == interactor.currentUser?.userId
    }

    /// The reader looking at their own profile as a follower sees it.
    private(set) var isAsFriend = false

    /// Their own, with what only they can do on it.
    var showsOwnThings: Bool { isOwnProfile && !isAsFriend }

    /// A private profile shows its lists, consistency and sessions only to its owner and its
    /// followers — and following a private profile needs its owner to accept a request first.
    /// Everyone else gets the header, the counts and a lock message.
    var isLocked: Bool {
        guard let profileUser, profileUser.isPrivate == true, !isOwnProfile else { return false }
        return !isFollowing
    }

    /// Whether the reader has blocked this profile, read live so the menu flips when the write lands.
    var isBlocked: Bool {
        guard let profileUser else { return false }
        return interactor.currentUser?.hasBlocked(profileUser.userId) ?? false
    }

    /// Nobody follows an account they have blocked, or themselves.
    var showsFollowButton: Bool {
        !isOwnProfile && !isBlocked
    }

    private var displayName: String {
        profileUser?.fullNameCalculated ?? "User"
    }

    /// The handle, as Instagram heads a profile with it; "Profile" until one is chosen.
    /// On the reader's own profile this would be everyone they follow, so it is left out there.
    var mutualFollowers: [UserModel] {
        guard !isOwnProfile, let profileFollowingIds = profileUser?.followingIds else { return [] }
        return interactor.followingUsers.filter { profileFollowingIds.contains($0.userId) }
    }

    /// Finished, non-rest sessions, newest first. The reader's own come from the local collection
    /// rather than a fetch; a locked profile shows none.
    var sessions: [WorkoutSessionModel] {
        guard !isLocked else { return [] }
        return (isOwnProfile ? interactor.workoutSessions : fetchedSessions)
            .filter { $0.isFinishedWorkout && !(isAsFriend && $0.isHidden(from: nil)) }
            .sorted { $0.dateCreated > $1.dateCreated }
    }

    /// This calendar week's sessions, through the one weekly rule the feed and circle goals use.
    private var thisWeekSessions: [WorkoutSessionModel] {
        guard let userId = profileUser?.userId else { return [] }
        return WorkoutSessionHighlights.sessions(of: userId, inWeekOf: .now, history: sessions)
    }

    var thisWeekWorkouts: Int { thisWeekSessions.count }

    /// The weekly streak stamped on the author's most recent session that carries one, from two
    /// weeks on.
    /// The reader cannot see anyone else's streak directly, so this is as fresh as their last
    /// finished workout.
    var latestStreak: Int? {
        guard let count = sessions.first(where: { $0.weekStreakCount != nil })?.weekStreakCount, count > 1 else { return nil }
        return count
    }

    /// One entry per calendar day with a finished session, for the consistency grid.
    var trainingDays: Set<Date> {
        Set(sessions.map { Calendar.current.startOfDay(for: $0.dateCreated) })
    }

    /// Only the reader's own mesocycle resolves without fetching someone else's mesocycles, which
    /// live under their own user document.
    var mesocycleName: String? {
        isOwnProfile ? interactor.activeMesocycle?.name : nil
    }

    init(interactor: SocialProfileInteractor, router: SocialProfileRouter) {
        self.interactor = interactor
        self.router = router
        self.reportFlow = ReportFlow(interactor: interactor, router: router)
        self.followFlow = FollowFlow(interactor: interactor, router: router)
    }

    func onViewAppear(delegate: SocialProfileDelegate) {
        profileUser = delegate.user
        isAsFriend = delegate.isAsFriend
        interactor.trackScreenEvent(event: Event.onAppear(delegate: delegate))
        loadFollowers(userId: delegate.user.userId)
        if !isLocked, !isOwnProfile {
            loadSessions(userId: delegate.user.userId)
        }
    }

    private func loadSessions(userId: String) {
        isLoadingSessions = true
        loadSessionsFailed = false
        Task {
            defer { isLoadingSessions = false }
            do {
                fetchedSessions = try await interactor.fetchWorkoutSessions(authorId: userId, limit: 30)
            } catch {
                interactor.trackEvent(event: Event.loadSessionsFail(error: error))
                loadSessionsFailed = true
            }
        }
    }

    func onRetryLoadSessionsPressed(delegate: SocialProfileDelegate) {
        loadSessions(userId: delegate.user.userId)
    }

    private func loadFollowers(userId: String) {
        Task {
            do {
                followers = try await interactor.fetchFollowers(userId: userId)
            } catch {
                // Silent — followers stay empty in mock mode
                interactor.trackEvent(event: Event.loadFollowersFail(error: error))
            }
        }
    }

    func onFollowersPressed() {
        guard !isLocked else { return }
        let delegate = FollowersListDelegate(followers: followers, canRemoveFollowers: showsOwnThings)
        router.showFollowersList(delegate: delegate)
    }

    func onMutualFollowersPressed() {
        let delegate = FollowersListDelegate(
            followers: mutualFollowers,
            title: String(localized: "People You Both Follow")
        )
        router.showFollowersList(delegate: delegate)
    }

    /// The profile's following list, fetched by id when asked for. Locked like the followers list.
    func onFollowingPressed() {
        guard let profileUser, !isLocked else { return }
        Task {
            do {
                let users = try await interactor.fetchUsers(userIds: profileUser.followingIds ?? [])
                router.showFollowersList(delegate: FollowersListDelegate(followers: users, title: String(localized: "Following")))
            } catch {
                interactor.trackEvent(event: Event.loadFollowingFail(error: error))
                router.showSimpleAlert(title: String(localized: "Unable to Load Following"), subtitle: String(localized: "Please try again."))
            }
        }
    }

    /// Follows a public profile, requests a private one, or takes back whichever is in place.
    func onFollowButtonPressed() {
        guard let profileUser else { return }
        switch followState {
        case .follow: interactor.trackEvent(event: Event.followPressed)
        case .following: interactor.trackEvent(event: Event.unfollowPressed)
        case .requested: interactor.trackEvent(event: Event.cancelRequestPressed)
        }
        followFlow.onButtonPressed(user: profileUser)
    }

    func onBlockMenuPressed() {
        if isBlocked {
            onUnblockPressed()
        } else {
            onBlockPressed()
        }
    }

    /// Blocking is asked about first: it also unfollows, and hides the person everywhere.
    func onBlockPressed() {
        guard profileUser != nil, !isOwnProfile else { return }
        router.showAlert(
            title: String(localized: "Block \(displayName)?"),
            subtitle: String(localized: "They will be hidden from your feed, comments, search and notifications, and you will stop following them."),
            buttons: {
                AnyView(
                    Group {
                        Button("Block", role: .destructive) {
                            self.onBlockConfirmed()
                        }
                        Button("Cancel", role: .cancel) { }
                    }
                )
            }
        )
    }

    func onBlockConfirmed() {
        guard let profileUser else { return }
        interactor.trackEvent(event: Event.blockConfirmed)
        interactor.trackEvent(event: Event.blockStart)
        Task {
            do {
                try await interactor.blockUser(userId: profileUser.userId)
                interactor.trackEvent(event: Event.blockSuccess)
            } catch {
                interactor.trackEvent(event: Event.blockFail(error: error))
                router.showSimpleAlert(title: String(localized: "Unable to Block User"), subtitle: String(localized: "Please try again."))
            }
        }
    }

    func onUnblockPressed() {
        guard let profileUser else { return }
        interactor.trackEvent(event: Event.unblockPressed)
        interactor.trackEvent(event: Event.unblockStart)
        Task {
            do {
                try await interactor.unblockUser(userId: profileUser.userId)
                interactor.trackEvent(event: Event.unblockSuccess)
            } catch {
                interactor.trackEvent(event: Event.unblockFail(error: error))
                router.showSimpleAlert(title: String(localized: "Unable to Unblock User"), subtitle: String(localized: "Please try again."))
            }
        }
    }

    func onReportPressed() {
        guard let profileUser, !isOwnProfile else { return }
        reportFlow.start(ReportedContent(type: .user, id: profileUser.userId, authorUserId: profileUser.userId, noun: "profile"))
    }

    func onSettingsPressed() {
        interactor.trackEvent(event: Event.settingsPressed)
        router.showSettingsView()
    }

    func onEditProfilePressed() {
        interactor.trackEvent(event: Event.editProfilePressed)
        router.showEditProfileView(delegate: EditProfileDelegate())
    }

    /// The invite link is the profile's shareable link: accepting it opens the inviter's profile.
    func onShareProfilePressed() async {
        guard interactor.ensureOnline(or: router) else { return }
        interactor.trackEvent(event: Event.shareProfilePressed)
        await InviteShareFlow(interactor: interactor, router: router).share()
    }

    func onDismissPressed() {
        router.dismissScreen()
    }

    func onViewDisappear(delegate: SocialProfileDelegate) {
        interactor.trackEvent(event: Event.onDisappear(delegate: delegate))
    }

    // MARK: - Empty and loading states

    /// Another user's sessions are fetched on appear; until they land the section shows a spinner
    /// rather than "No workouts yet".
    private(set) var isLoadingSessions = false
    private(set) var loadSessionsFailed = false
}

extension SocialProfilePresenter {

    enum Event: LoggableEvent {
        case onAppear(delegate: SocialProfileDelegate)
        case onDisappear(delegate: SocialProfileDelegate)
        case followPressed
        case unfollowPressed
        case cancelRequestPressed
        case blockConfirmed
        case unblockPressed
        case blockStart
        case blockSuccess
        case blockFail(error: Error)
        case unblockStart
        case unblockSuccess
        case unblockFail(error: Error)
        case loadSessionsFail(error: Error)
        case loadFollowersFail(error: Error)
        case loadFollowingFail(error: Error)
        case settingsPressed
        case editProfilePressed
        case shareProfilePressed

        var eventName: String {
            switch self {
            case .onAppear:                 return "SocialProfileView_Appear"
            case .onDisappear:              return "SocialProfileView_Disappear"
            case .followPressed:            return "SocialProfileView_Follow_Pressed"
            case .unfollowPressed:          return "SocialProfileView_Unfollow_Pressed"
            case .cancelRequestPressed:     return "SocialProfileView_CancelRequest_Pressed"
            case .blockConfirmed:           return "SocialProfileView_Block_Confirmed"
            case .unblockPressed:           return "SocialProfileView_Unblock_Pressed"
            case .blockStart:               return "SocialProfileView_Block_Start"
            case .blockSuccess:             return "SocialProfileView_Block_Success"
            case .blockFail:                return "SocialProfileView_Block_Fail"
            case .unblockStart:             return "SocialProfileView_Unblock_Start"
            case .unblockSuccess:           return "SocialProfileView_Unblock_Success"
            case .unblockFail:              return "SocialProfileView_Unblock_Fail"
            case .loadSessionsFail:         return "SocialProfileView_LoadSessions_Fail"
            case .loadFollowersFail:        return "SocialProfileView_LoadFollowers_Fail"
            case .loadFollowingFail:        return "SocialProfileView_LoadFollowing_Fail"
            case .settingsPressed:          return "SocialProfileView_Settings_Pressed"
            case .editProfilePressed:       return "SocialProfileView_EditProfile_Pressed"
            case .shareProfilePressed:      return "SocialProfileView_ShareProfile_Pressed"
            }
        }
        
        var parameters: [String: Any]? {
            switch self {
            case .onAppear(delegate: let delegate), .onDisappear(delegate: let delegate):
                return delegate.eventParameters
            case .blockFail(error: let error), .unblockFail(error: let error), .loadSessionsFail(error: let error),
                 .loadFollowersFail(error: let error), .loadFollowingFail(error: let error):
                return error.eventParameters
            default:
                return nil
            }
        }
        
        var type: LogType {
            switch self {
            case .blockFail, .unblockFail, .loadSessionsFail, .loadFollowingFail:
                return .severe
            case .loadFollowersFail:
                return .warning
            default:
                return .analytic
            }
        }
    }

}

// MARK: - CircleGoals

extension SocialProfilePresenter {

    /// The owner's own weekly goal, read live so it changes when the sheet saves. Nil on anyone
    /// else's profile.
    var weeklyGoalText: String? {
        guard showsOwnThings, let user = interactor.currentUser else { return nil }
        let goal = CircleWeek.goal(for: user)
        return user.weeklySessionGoal == nil
            ? String(localized: "Set a weekly goal")
            : String(AttributedString(localized: "Goal: ^[\(goal) session](inflect: true) a week").characters)
    }

    func onWeeklyGoalPressed() {
        guard isOwnProfile else { return }
        interactor.trackEvent(eventName: "SocialProfileView_WeeklyGoal_Pressed", parameters: nil, type: .analytic)
        router.showWeeklyGoalView()
    }
}

// MARK: - The person's page

extension SocialProfilePresenter {

    var name: String {
        guard let user else { return "" }
        return user.fullNameCalculated ?? user.commonNameCalculated ?? String(localized: "Unknown")
    }

    var firstName: String { user?.firstNameCalculated ?? name }

    /// "@mayalifts, follows you"
    var subtitle: String {
        [user?.username.map { "@\($0)" }, followsYou ? String(localized: "follows you") : nil, isMuted ? String(localized: "muted") : nil]
            .compactMap { $0 }
            .joined(separator: ", ")
    }

    /// A friend of the reader's who follows them, for a page there is nothing else to say on.
    var friendWhoFollows: String? {
        guard let user, !isOwnProfile else { return nil }
        return interactor.followingUsers.first { $0.followingIds?.contains(user.userId) == true }?.firstNameCalculated
    }

    /// Nil where the reader can't see their workouts.
    var weekFraction: Double? {
        guard let user, !isLocked, !isBlocked else { return nil }
        return CircleWeek.progress(sessions: thisWeekWorkouts, goal: CircleWeek.goal(for: user))
    }

    /// The big figure over the grid: the weeks in a row, or with no streak this week against their goal.
    var headline: (figure: String, unit: String) {
        if let streak = latestStreak { return (streak.formatted(), String(localized: "weeks in a row")) }
        let goal = user.map(CircleWeek.goal) ?? CircleWeek.defaultGoal
        return (thisWeekWorkouts.formatted(), String(localized: "of \(goal) this week"))
    }

    var rackedWorkouts: Int { sessions.count }

    /// The longest run of weeks any workout was stamped with.
    var bestStreak: Int { sessions.compactMap(\.weekStreakCount).max() ?? 0 }

    /// "today", "yesterday", "Friday", "December 12"
    func when(_ session: WorkoutSessionModel) -> String {
        if Calendar.current.isDateInToday(session.dateCreated) { return String(localized: "today") }
        if Calendar.current.isDateInYesterday(session.dateCreated) { return String(localized: "yesterday") }
        return CircleWords.day(session.dateCreated)
    }

    /// The weight lifted in the reader's unit, or the sets where nothing was.
    func figure(of session: WorkoutSessionModel) -> (value: String, unit: String) {
        guard session.loggedVolumeKg > 0 else { return (session.loggedSetCount.formatted(), String(localized: "sets")) }
        let isPounds = interactor.currentUser?.submittedWeightUnitPreference == .pounds
        let value = UnitConversion.convertWeight(session.loggedVolumeKg, to: isPounds ? ExerciseWeightUnit.pounds : .kilograms)
        return (
            value.formatted(.number.precision(.fractionLength(0))),
            (isPounds ? ExerciseWeightUnit.pounds : .kilograms).abbreviation
        )
    }

    func imageName(of session: WorkoutSessionModel) -> String? {
        session.exercises.lazy.compactMap { $0.imageName(in: self.interactor.allExercises) }.first
    }

    func onSessionPressed(_ session: WorkoutSessionModel) {
        router.showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate(workoutSession: session))
    }

    /// Someone who follows back can be sent something; anyone else hasn't asked to hear from the reader.
    var canSend: Bool { isFollowing && followsYou && !isBlocked && !sendable.isEmpty }

    /// The plan under way, then the reader's own workouts.
    var sendable: [ShareModel.Payload] {
        let plan = interactor.activeMesocycle.map { [ShareModel.Payload.mesocycle($0)] } ?? []
        let readerId = interactor.currentUser?.userId
        return plan + interactor.allWorkoutTemplates.filter { $0.authorId == readerId }.prefix(12).map(ShareModel.Payload.template)
    }

    func onSendPressed(_ payload: ShareModel.Payload) {
        guard let user else { return }
        interactor.trackEvent(eventName: "SocialProfileView_Send_Pressed", parameters: nil, type: .analytic)
        router.showShareToFollowerView(delegate: ShareToFollowerDelegate(payload: payload, recipientId: user.userId))
    }
}
