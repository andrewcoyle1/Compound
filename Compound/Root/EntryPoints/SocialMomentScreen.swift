//
//  SocialMomentScreen.swift
//  Compound
//
//  Social at one moment, for screenshots and previews: the same screens with friends and workouts made up
//  here. Nothing is saved or sent.
//

import SwiftUI

/// Named by the launch argument that opens it, which `scripts/screenshots.sh` finds here.
enum SocialMoment: String, CaseIterable {
    case workout = "STARTSCREEN_SOCIAL_WORKOUT"
    case quiet = "STARTSCREEN_SOCIAL_QUIET"
    case full = "STARTSCREEN_SOCIAL_FULL"
    case newWeek = "STARTSCREEN_SOCIAL_NEW_WEEK"
    case alone = "STARTSCREEN_SOCIAL_ALONE"
    /// Friends followed, and none of them follows back yet.
    case waiting = "STARTSCREEN_SOCIAL_WAITING"
    case whoSees = "STARTSCREEN_SOCIAL_WHO_SEES"
    case findPeople = "STARTSCREEN_FIND_PEOPLE"
    case inviteFriend = "STARTSCREEN_MY_CODE"
    case inviteCode = "STARTSCREEN_ENTER_CODE"
    case people = "STARTSCREEN_YOUR_PEOPLE"
    case onBar = "STARTSCREEN_ON_YOUR_BAR"
    case personMore = "STARTSCREEN_PERSON_MORE"
    case locked = "STARTSCREEN_LOCKED_PROFILE"
    case challenge = "STARTSCREEN_CHALLENGE_BLOCKS"
    case challengeWon = "STARTSCREEN_CHALLENGE_WON"
    case newChallenge = "STARTSCREEN_CHALLENGE_NEW"
    /// Asked into one done together, then that one under way, and full.
    case challengeAsked = "STARTSCREEN_CHALLENGE_ASKED"
    case together = "STARTSCREEN_CHALLENGE_TOGETHER"
    case togetherFilled = "STARTSCREEN_CHALLENGE_FILLED"
    case group = "STARTSCREEN_GROUP_BAR"
    case newGroup = "STARTSCREEN_GROUP_NEW"
    case groupAsked = "STARTSCREEN_GROUP_ASKED"
}

struct SocialMomentScreen: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: SocialMoment

    @State private var sample: SocialSample?

    var body: some View {
        if let sample {
            screen(sample)
        } else {
            ProgressView().task { sample = SocialSample(base: builder.interactor, moment: moment) }
        }
    }

    @ViewBuilder
    private func screen(_ sample: SocialSample) -> some View {
        let coreRouter = CoreRouter(router: router, builder: builder)
        switch moment {
        case .workout, .quiet, .full, .newWeek, .alone, .waiting, .whoSees, .group: social(sample, router: coreRouter)
        case .findPeople: FindPeopleView(presenter: FindPeoplePresenter(interactor: sample, router: coreRouter))
        case .inviteFriend, .inviteCode: invite(sample, router: coreRouter)
        case .people: CirclePeopleView(presenter: SocialPresenter(interactor: sample, router: coreRouter))
        case .onBar: BarPeopleView(presenter: BarPeoplePresenter(interactor: sample, router: coreRouter))
        case .personMore:
            PersonMoreView(
                delegate: PersonMoreDelegate(
                    name: "Jonas Keller", firstName: "Jonas", choices: [.mute, .unfollow, .remove, .report, .block], onPicked: { _ in }
                ),
                onPick: { _ in },
                onClose: { }
            )
        case .locked:
            builder.socialProfileView(router: router, delegate: SocialProfileDelegate(
                user: UserModel(userId: "sample-rosa", submittedFirstName: "Rosa", isPrivate: true)
            ))
        case .challenge, .challengeWon, .challengeAsked, .together, .togetherFilled: challenge(sample, router: coreRouter)
        case .newChallenge: CreateChallengeView(presenter: CreateChallengePresenter(interactor: sample, router: coreRouter))
        case .newGroup, .groupAsked: groupSheet(sample, router: coreRouter)
        }
    }

    @ViewBuilder
    private func invite(_ sample: SocialSample, router: CoreRouter) -> some View {
        if moment == .inviteFriend {
            InviteFriendView(presenter: InviteFriendPresenter(interactor: sample, router: router))
        } else {
            InviteCodeView(presenter: InviteCodePresenter(interactor: sample, router: router))
        }
    }

    @ViewBuilder
    private func groupSheet(_ sample: SocialSample, router: CoreRouter) -> some View {
        if moment == .newGroup {
            NewGroupView(presenter: NewGroupPresenter(interactor: sample, router: router, delegate: NewGroupDelegate()))
        } else {
            GroupInvitationView(presenter: GroupInvitationPresenter(
                interactor: sample, router: router, delegate: GroupInvitationDelegate(group: SocialSample.group)
            ))
        }
    }

    private func today(_ router: CoreRouter) -> TodaysWorkoutCardPresenter {
        TodaysWorkoutCardPresenter(interactor: builder.interactor, router: router)
    }

    private func social(_ sample: SocialSample, router: CoreRouter) -> some View {
        let presenter = SocialPresenter(interactor: sample, router: router)
        if moment == .quiet { presenter.pickedPersonId = "tom" }
        if moment == .group { presenter.pickedGroupId = SocialSample.group.id }
        return SocialView(presenter: presenter, today: today(router), delegate: SocialDelegate())
    }

    private func challenge(_ sample: SocialSample, router: CoreRouter) -> some View {
        ChallengeDetailView(
            presenter: ChallengeDetailPresenter(
                interactor: sample, router: router, delegate: ChallengeDetailDelegate(challenge: sample.challenges[0])
            ),
            today: today(router)
        )
    }
}

/// Three friends and a week of workouts.
@Observable
@MainActor
final class SocialSample {

    private let base: CoreInteractor
    private(set) var currentUser: UserModel?
    let followingUsers: [UserModel]
    private(set) var workoutSessions: [WorkoutSessionModel] = []
    private(set) var followingWorkoutSessions: [WorkoutSessionModel] = []
    private(set) var challenges: [ChallengeModel] = []
    private(set) var groups: [FriendGroup] = []
    private var progress: [String: Int] = ["maya": 7, "sample": 5, "priya": 4]
    private var nudged: Set<String> = []
    var privateUserSettings = PrivateUserSettings()

    init(base: CoreInteractor, moment: SocialMoment) {
        self.base = base
        let names = ["maya": "Maya", "tom": "Tom", "priya": "Priya"]
        let friends = moment == .alone ? [] : ["maya", "tom", "priya"]
        currentUser = Self.reader(following: friends, isPrivate: moment == .whoSees ? nil : false)
        followingUsers = friends.map { id in
            let following = (moment == .waiting ? [] : ["sample"]) + (id == "tom" ? ["sofia", "ben"] : ["sofia"])
            return UserModel(userId: id, submittedFirstName: names[id], followingIds: following, weeklySessionGoal: id == "maya" ? 4 : 3)
        }
        let isWon = moment == .challengeWon
        if isWon { progress = ["maya": 9, "sample": 8, "priya": 8] }
        challenges = [ChallengeModel(
            id: "sample-challenge", ownerId: "sample", title: "Eight in Two Weeks", targetSessions: 8,
            startsAt: .now.addingTimeInterval(-9 * 86_400), endsAt: .now.addingTimeInterval(isWon ? -60 : 4.5 * 86_400),
            memberIds: ["sample", "maya", "priya"]
        )]
        if [.challengeAsked, .together, .togetherFilled].contains(moment) {
            challenges = [Self.together(isAsked: moment == .challengeAsked)]
            // How it goes is for the people in it, so someone asked sees an empty bar.
            progress = moment == .challengeAsked ? [:] : moment == .togetherFilled ? ["maya": 9, "sample": 8, "priya": 7] : ["maya": 6, "sample": 5, "priya": 3]
        }
        if moment == .group { groups = [Self.group] }
        lay(moment, friends: friends)
    }

    private static func together(isAsked: Bool) -> ChallengeModel {
        ChallengeModel(
            id: "sample-together", ownerId: "maya", title: "24 Together", targetSessions: 24,
            startsAt: .now.addingTimeInterval((isAsked ? 0 : -9.5) * 86_400), endsAt: .now.addingTimeInterval((isAsked ? 14 : 4.5) * 86_400),
            memberIds: ["maya", "priya"] + (isAsked ? [] : ["sample"]), kind: ChallengeModel.together,
            invitedIds: ["tom"] + (isAsked ? ["sample"] : [])
        )
    }

    /// Sam and Rosa are in it, and the reader doesn't follow them.
    static let group = FriendGroup(
        id: "sample-group", ownerId: "sam", name: "Garage Crew", memberIds: ["sam", "maya", "rosa", "sample"], invitedIds: ["tom"]
    )
    private static let strangers = ["sam": "Sam", "rosa": "Rosa", "sofia": "Sofia", "ben": "Ben"]

    func groupWeeks(groupId: String) -> [String: GroupWeek] {
        let now = Date.now
        func week(_ count: Int, goal: Int, lastAgo: Double) -> GroupWeek {
            GroupWeek(trainedAt: (0..<count).map { now.addingTimeInterval(-lastAgo - Double($0) * 1_800) }, goal: goal)
        }
        return [
            "sam": week(2, goal: 4, lastAgo: 9_000), "maya": week(3, goal: 4, lastAgo: 12_000),
            "rosa": week(4, goal: 5, lastAgo: 3_600), "sample": week(2, goal: 4, lastAgo: 15_000)
        ]
    }

    private static func reader(following: [String], isPrivate: Bool?) -> UserModel {
        UserModel(userId: "sample", submittedFirstName: "Andrew", followingIds: following, isPrivate: isPrivate, weeklySessionGoal: 4)
    }

    private func lay(_ moment: SocialMoment, friends: [String]) {
        let week = Calendar.current.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        let isFull = moment == .full
        let counts = isFull ? ["maya": 4, "tom": 3, "priya": 3, "sample": 4] : ["maya": 3, "tom": 0, "priya": 2, "sample": 2]
        // Last week's for a new one; this week's all lie between its start and now.
        let start = moment == .newWeek ? week.addingTimeInterval(-5 * 86_400) : week
        let length = moment == .newWeek ? 4 * 86_400 : max(Date.now.timeIntervalSince(week) - 2_400, 60)
        for id in friends + ["sample"] {
            let count = counts[id] ?? 0
            let sessions = (0..<count).map { index in
                session("\(id)-\(index)", by: id, on: start.addingTimeInterval(length * Double(index + 1) / Double(max(count, 1)) - (id == "maya" ? 0 : 60)))
            }
            if id == "sample" { workoutSessions = sessions } else { followingWorkoutSessions += sessions }
        }
    }

    private func session(_ id: String, by author: String, on date: Date) -> WorkoutSessionModel {
        let squat = base.allExercises.first { $0.id == "system-barbell-squat" }
        let sets = (0..<6).map { index in
            WorkoutSetModel(
                id: "\(id)-set-\(index)", authorId: author, index: index + 1, reps: 8, weightKg: 100, isWarmup: false,
                completedAt: date, dateCreated: date
            )
        }
        let exercise = WorkoutExerciseModel(
            id: "\(id)-squat", authorId: author, templateId: squat?.id ?? "squat", name: squat?.name ?? "Barbell Squat",
            trackingMode: .weightReps, index: 1, sets: sets
        )
        return WorkoutSessionModel(
            id: id, authorId: author, name: "Leg Day", dateCreated: date, endedAt: date.addingTimeInterval(1), exercises: [exercise],
            likedByUserIds: author == "maya" ? ["priya", "tom"] : []
        )
    }
}

extension SocialSample: SocialInteractor, FindPeopleInteractor, InviteLinkInteractor, BarPeopleInteractor, CreateChallengeInteractor, ChallengeDetailInteractor,
    NewGroupInteractor, GroupInvitationInteractor {

    var userImageUrl: String? { nil }
    func updatePrivateUserSettings(_ change: (inout PrivateUserSettings) -> Void) async throws { change(&privateUserSettings) }
    var activityNotifications: [ActivityNotificationModel] { [] }
    var incomingFollowRequests: [FollowRequestModel] { [] }
    var hasLoadedFollowingSessions: Bool { true }
    var allExercises: [ExerciseModel] { base.allExercises }
    var allWorkoutTemplates: [WorkoutTemplateModel] { base.allWorkoutTemplates }
    var sentFollowRequestIds: Set<String> { [] }
    var nudgedUserIdsToday: Set<String> { nudged }

    func nudgeUser(userId: String) async throws { nudged.insert(userId) }
    func updatePrivacy(isPrivate: Bool) async throws { currentUser = Self.reader(following: followingUsers.map(\.userId), isPrivate: isPrivate) }
    func fetchActivityNotifications() async throws { }
    func fetchWorkoutSession(id: String, authorId: String) async throws -> WorkoutSessionModel {
        try await base.fetchWorkoutSession(id: id, authorId: authorId)
    }
    func fetchShare(id: String) async throws -> ShareModel { try await base.fetchShare(id: id) }
    func fetchChallenge(id: String) async throws -> ChallengeModel { try await base.fetchChallenge(id: id) }
    func workoutSessions(authoredBy authorId: String) -> [WorkoutSessionModel] {
        (workoutSessions + followingWorkoutSessions).filter { $0.authorId == authorId }
    }
    func likeSession(sessionId: String, authorId: String, userId: String) async throws { }
    func unlikeSession(sessionId: String, authorId: String, userId: String) async throws { }
    func saveWorkoutTemplate(workoutTemplate: WorkoutTemplateModel, image: PlatformImage?) async throws { }
    func report(contentType: ReportContentType, contentId: String, authorUserId: String?, reason: ReportReason, notes: String?) async throws { }

    func followUser(userId: String) async throws { }
    func unfollowUser(userId: String) async throws { }
    func sendFollowRequest(to user: UserModel) async throws { }
    func cancelFollowRequest(userId: String) async throws { }
    func fetchUsers(userIds: [String]) async throws -> [UserModel] {
        [
            UserModel(userId: "sofia", submittedFirstName: "Sofia"),
            UserModel(userId: "ben", submittedFirstName: "Ben")
        ].filter { userIds.contains($0.userId) }
    }
    func searchUsers(query: String) async throws -> [UserModel] { [] }

    func myInvite() async throws -> InviteModel { InviteModel(code: MockInviteService.sampleCode, inviterId: "sample") }
    func acceptInvite(code: String) async throws -> (inviter: UserModel, acceptance: InviteAcceptance) { throw InviteError.notFound }

    func challengeProgress(challengeId: String) -> [String: Int] { progress }
    func refreshChallenges() async throws { }
    func refreshChallengeProgress(challengeId: String) async throws { }
    func getUser(userId: String) async throws -> UserModel {
        UserModel(userId: userId, submittedFirstName: Self.strangers[userId], isPrivate: userId == "rosa", weeklySessionGoal: 4)
    }
    func leaveChallenge(id: String) async throws { }
    func createChallenge(_ plan: ChallengePlan) async throws -> ChallengeModel { challenges[0] }

    func trackEvent(eventName: String, parameters: [String: Any]?, type: LogType) { base.trackEvent(eventName: eventName, parameters: parameters, type: type) }
    func trackEvent(event: AnyLoggableEvent) { base.trackEvent(event: event) }
    func trackEvent(event: LoggableEvent) { base.trackEvent(event: event) }
    func trackScreenEvent(event: LoggableEvent) { base.trackScreenEvent(event: event) }
    func playHaptic(option: HapticOption) { base.playHaptic(option: option) }
    func showAppToast(_ toast: AppToast) { base.showAppToast(toast) }
}

#Preview("A friend's workout") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in SocialMomentScreen(builder: builder, router: router, moment: .workout) }
}

#Preview("A group") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in SocialMomentScreen(builder: builder, router: router, moment: .group) }
}

#Preview("A challenge") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in SocialMomentScreen(builder: builder, router: router, moment: .challenge) }
}
