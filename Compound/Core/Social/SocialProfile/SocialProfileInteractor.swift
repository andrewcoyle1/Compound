import SwiftUI

@MainActor
protocol SocialProfileInteractor: WorkoutSessionRowInteractor, FollowInteractor, InviteLinkInteractor, TrainingBreaking {
    var auth: UserAuthInfo? { get }
    var privateUserSettings: PrivateUserSettings { get }
    var followingUsers: [UserModel] { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var weeklyStreak: WeeklyStreak { get }
    var activeMesocycle: Mesocycle? { get }
    var activeSession: WorkoutSessionModel? { get }
    func startBlankWorkout() async throws
    func deleteActiveSession() throws
    /// Every one since a day, or the last few where there are none.
    func fetchWorkoutSessions(authorId: String, since: Date) async throws -> [WorkoutSessionModel]
    func fetchFollowers(userId: String) async throws -> [UserModel]
    func fetchUsers(userIds: [String]) async throws -> [UserModel]
    func blockUser(userId: String) async throws
    func unblockUser(userId: String) async throws
    func removeFollower(userId: String) async throws
    func updatePrivateUserSettings(_ change: (inout PrivateUserSettings) -> Void) async throws
}

extension CoreInteractor: SocialProfileInteractor { }
