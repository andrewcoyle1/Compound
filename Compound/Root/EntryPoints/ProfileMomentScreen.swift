//
//  ProfileMomentScreen.swift
//  Compound
//
//  A profile at one moment, for screenshots and previews: the same page with a person and workouts made up here.
//  Nothing is saved or sent.
//

import SwiftUI

/// Named by the launch argument that opens it, which `scripts/screenshots.sh` finds here.
enum ProfileMoment: String, CaseIterable {
    case own = "STARTSCREEN_PROFILE_OWN"
    case newHere = "STARTSCREEN_PROFILE_NEW"
    case guest = "STARTSCREEN_PROFILE_GUEST"
    case plate = "STARTSCREEN_PROFILE_PLATE"
    case onBreak = "STARTSCREEN_PROFILE_BREAK"
    case years = "STARTSCREEN_PROFILE_YEARS"
    case asFriend = "STARTSCREEN_PROFILE_AS_FRIEND"
    case friend = "STARTSCREEN_PROFILE_FRIEND"
    case friendAway = "STARTSCREEN_PROFILE_AWAY"
    case week = "STARTSCREEN_PROFILE_WEEK"
    case card = "STARTSCREEN_PROFILE_CARD"

    var isFriend: Bool { self == .friend || self == .friendAway }
}

struct ProfileMomentScreen: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: ProfileMoment

    @State private var sample: ProfileSample?

    var body: some View {
        if let sample {
            screen(sample)
        } else {
            ProgressView().task { sample = ProfileSample(base: builder.interactor, moment: moment) }
        }
    }

    @ViewBuilder
    private func screen(_ sample: ProfileSample) -> some View {
        let coreRouter = CoreRouter(router: router, builder: builder)
        switch moment {
        case .week:
            if let week = TrainingWeek.all(of: sample.workoutSessions).dropLast().last {
                ProfileWeekView(presenter: ProfileWeekPresenter(
                    interactor: sample, router: coreRouter, delegate: ProfileWeekDelegate(week: week, isOwn: true)
                ))
            }
        case .card:
            PlateShareCardView(plate: ProfilePlate(
                milestone: Milestone(kind: .workouts, count: 100, isEarned: true), day: .now, workoutName: "Leg Day"
            ))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.black)
        default:
            SocialProfileView(
                presenter: SocialProfilePresenter(interactor: sample, router: coreRouter),
                delegate: SocialProfileDelegate(
                    user: sample.person, isPresentedModally: !moment.isFriend && moment != .asFriend, isAsFriend: moment == .asFriend
                )
            )
        }
    }
}

/// The reader, four friends, and the workouts of whoever's page it is.
@Observable
@MainActor
final class ProfileSample {

    private let base: CoreInteractor
    private let moment: ProfileMoment
    private(set) var currentUser: UserModel?
    let followingUsers: [UserModel]
    private(set) var workoutSessions: [WorkoutSessionModel] = []
    private var friendSessions: [WorkoutSessionModel] = []
    var privateUserSettings = PrivateUserSettings()

    /// Whose page it is.
    var person: UserModel { (moment == .friendAway ? followingUsers[1] : moment.isFriend ? followingUsers[0] : currentUser) ?? .mock }

    init(base: CoreInteractor, moment: ProfileMoment) {
        self.base = base
        self.moment = moment
        let people = moment == .newHere || moment == .guest ? [] : [("maya", "Maya", "Chen"), ("tom", "Tom", "Reid"), ("priya", "Priya", "Shah"), ("sam", "Sam", "Ortiz")]
        followingUsers = people.map { id, first, last in
            UserModel(userId: id, submittedFirstName: first, submittedLastName: last, followingIds: ["sample"], weeklySessionGoal: 3)
        }
        currentUser = UserModel(
            userId: "sample", submittedFirstName: moment == .guest ? nil : "Alex", submittedLastName: moment == .guest ? nil : "Morgan",
            followingIds: people.map(\.0), weeklySessionGoal: 3
        )
        switch moment {
        case .newHere: break
        case .guest: workoutSessions = sessions(12, by: "sample", endingAgo: 1)
        case .plate: workoutSessions = sessions(100, by: "sample", endingAgo: 0)
        case .years: workoutSessions = sessions(548, by: "sample", endingAgo: 1)
        case .onBreak: workoutSessions = sessions(112, by: "sample", endingAgo: 16)
        case .friend: friendSessions = sessions(46, by: "maya", endingAgo: 0)
        case .friendAway: friendSessions = sessions(25, by: "tom", endingAgo: 24)
        default: workoutSessions = sessions(112, by: "sample", endingAgo: 1)
        }
        if moment == .onBreak {
            let today = Calendar.current.startOfDay(for: .now)
            privateUserSettings.trainingBreaks = [TrainingBreak(from: today.addingTimeInterval(-15 * 86_400), until: today.addingTimeInterval(10 * 86_400))]
        }
    }

    /// About three a week, the last one so many days ago.
    private func sessions(_ count: Int, by author: String, endingAgo days: Int) -> [WorkoutSessionModel] {
        let gaps = [2, 2, 3, 2, 2, 3, 2, 1, 2, 3]
        var ago = days
        return (0..<count).map { index in
            defer { ago += gaps[index % gaps.count] }
            let start = Date.now.addingTimeInterval(-Double(ago) * 86_400 - 4_000)
            return session("\(author)-\(index)", by: author, on: start, place: index, streak: max(1, (count - index) / 3))
        }
    }

    private func session(_ id: String, by author: String, on date: Date, place: Int, streak: Int) -> WorkoutSessionModel {
        let days = [("Leg Day", "system-barbell-squat", "Barbell Squat"), ("Push Day", "system-barbell-bench-press", "Barbell Bench Press"), ("Pull Day", "system-bent-over-barbell-row", "Bent Over Barbell Row")]
        let day = days[place % days.count]
        let known = base.allExercises.first { $0.id == day.1 } ?? base.allExercises.first { $0.name == day.2 }
        let sets = (0..<5).map { index in
            WorkoutSetModel(
                id: "\(id)-set-\(index)", authorId: author, index: index + 1, reps: 8, weightKg: 80, isWarmup: false, completedAt: date, dateCreated: date
            )
        }
        let exercise = WorkoutExerciseModel(
            id: "\(id)-first", authorId: author, templateId: known?.id ?? day.1, name: known?.name ?? day.2, trackingMode: .weightReps, index: 1, sets: sets
        )
        return WorkoutSessionModel(
            id: id, authorId: author, name: day.0, dateCreated: date, endedAt: date.addingTimeInterval(52 * 60), exercises: [exercise], weekStreakCount: streak
        )
    }
}

extension ProfileSample: SocialProfileInteractor, ProfileWeekInteractor {

    var auth: UserAuthInfo? { UserAuthInfo(uid: "sample", isAnonymous: moment == .guest, authProviders: moment == .guest ? [] : [.apple]) }
    var allExercises: [ExerciseModel] { base.allExercises }
    var allWorkoutTemplates: [WorkoutTemplateModel] { base.allWorkoutTemplates }
    var activeMesocycle: Mesocycle? { base.activeMesocycle ?? Mesocycle.mocks.first }
    var activeSession: WorkoutSessionModel? { nil }
    var sentFollowRequestIds: Set<String> { [] }
    var weeklyStreak: WeeklyStreak {
        let weeks = workoutSessions.first?.weekStreakCount ?? 0
        return WeeklyStreak(
            weeks: weeks, best: weeks, sessionsThisWeek: 2, goal: 3, daysRemaining: 3, trainedToday: false, weekEndsAt: .now, lastTrainedAt: nil
        )
    }
    var trainingBreaks: [TrainingBreak] { privateUserSettings.trainingBreaks ?? [] }
    var breakUntil: Date? { privateUserSettings.breakUntil() }
    func friendAwayUntil(_ userId: String) -> Date? { moment == .friendAway && userId == "tom" ? .now.addingTimeInterval(10 * 86_400) : nil }

    func workoutSessions(authoredBy authorId: String) -> [WorkoutSessionModel] { friendSessions.filter { $0.authorId == authorId } }
    func fetchWorkoutSessions(authorId: String, since: Date) async throws -> [WorkoutSessionModel] { workoutSessions(authoredBy: authorId) }
    func fetchFollowers(userId: String) async throws -> [UserModel] { followingUsers }
    func fetchUsers(userIds: [String]) async throws -> [UserModel] { followingUsers.filter { userIds.contains($0.userId) } }
    func startBlankWorkout() async throws { }
    func deleteActiveSession() throws { }
    func blockUser(userId: String) async throws { }
    func unblockUser(userId: String) async throws { }
    func removeFollower(userId: String) async throws { }
    func updatePrivateUserSettings(_ change: (inout PrivateUserSettings) -> Void) async throws { change(&privateUserSettings) }
    func likeSession(sessionId: String, authorId: String, userId: String) async throws { }
    func unlikeSession(sessionId: String, authorId: String, userId: String) async throws { }
    func saveWorkoutTemplate(workoutTemplate: WorkoutTemplateModel, image: PlatformImage?) async throws { }
    func report(contentType: ReportContentType, contentId: String, authorUserId: String?, reason: ReportReason, notes: String?) async throws { }
    func followUser(userId: String) async throws { }
    func unfollowUser(userId: String) async throws { }
    func sendFollowRequest(to user: UserModel) async throws { }
    func cancelFollowRequest(userId: String) async throws { }
    func myInvite() async throws -> InviteModel { InviteModel(code: MockInviteService.sampleCode, inviterId: "sample") }

    func trackEvent(eventName: String, parameters: [String: Any]?, type: LogType) { base.trackEvent(eventName: eventName, parameters: parameters, type: type) }
    func trackEvent(event: AnyLoggableEvent) { base.trackEvent(event: event) }
    func trackEvent(event: LoggableEvent) { base.trackEvent(event: event) }
    func trackScreenEvent(event: LoggableEvent) { base.trackScreenEvent(event: event) }
    func playHaptic(option: HapticOption) { base.playHaptic(option: option) }
    func showAppToast(_ toast: AppToast) { base.showAppToast(toast) }
}

#Preview("Your own") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in ProfileMomentScreen(builder: builder, router: router, moment: .own) }
}

#Preview("New here") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in ProfileMomentScreen(builder: builder, router: router, moment: .newHere) }
}

#Preview("A friend") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in ProfileMomentScreen(builder: builder, router: router, moment: .friend) }
}
