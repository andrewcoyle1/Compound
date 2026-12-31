import SwiftUI

@MainActor
protocol SocialProfileInteractor: ReportInteractor, FollowInteractor, InviteLinkInteractor {
    var privateUserSettings: PrivateUserSettings { get }
    var followingUsers: [UserModel] { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var activeMesocycle: Mesocycle? { get }
    var allExercises: [ExerciseModel] { get }
    var allWorkoutTemplates: [WorkoutTemplateModel] { get }
    func fetchWorkoutSessions(authorId: String, limit: Int) async throws -> [WorkoutSessionModel]
    func fetchFollowers(userId: String) async throws -> [UserModel]
    func fetchUsers(userIds: [String]) async throws -> [UserModel]
    func blockUser(userId: String) async throws
    func unblockUser(userId: String) async throws
    func removeFollower(userId: String) async throws
    func updatePrivateUserSettings(_ change: (inout PrivateUserSettings) -> Void) async throws
}

extension CoreInteractor: SocialProfileInteractor { }
