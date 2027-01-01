import SwiftUI

@MainActor
protocol SocialInteractor: FollowInteractor, InviteAcceptInteractor, WorkoutSessionRowInteractor, TrainingBreaking, ChallengeJoining, GroupSharing {
    var userImageUrl: String? { get }
    var currentUser: UserModel? { get }
    var privateUserSettings: PrivateUserSettings { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var activityNotifications: [ActivityNotificationModel] { get }
    var incomingFollowRequests: [FollowRequestModel] { get }
    var followingWorkoutSessions: [WorkoutSessionModel] { get }
    var followingUsers: [UserModel] { get }
    var nudgedUserIdsToday: Set<String> { get }
    func nudgeUser(userId: String) async throws
    func updatePrivacy(isPrivate: Bool) async throws
    func fetchActivityNotifications() async throws
    func fetchWorkoutSession(id: String, authorId: String) async throws -> WorkoutSessionModel
    func getUser(userId: String) async throws -> UserModel
    func fetchShare(id: String) async throws -> ShareModel
    // MARK: - Challenges
    func fetchChallenge(id: String) async throws -> ChallengeModel
    var challenges: [ChallengeModel] { get }
    func challengeProgress(challengeId: String) -> [String: Int]
    func refreshChallenges() async throws
    // MARK: - FeedLoading
    var hasLoadedFollowingSessions: Bool { get }
}

extension CoreInteractor: SocialInteractor { }
