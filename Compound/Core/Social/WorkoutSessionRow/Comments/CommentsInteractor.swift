//
//  CommentsInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 08/03/2026.
//

@MainActor
protocol CommentsInteractor: ReportInteractor {
    var currentUser: UserModel? { get }
    var followingUsers: [UserModel] { get }
    func getUser(userId: String) async throws -> UserModel
    func fetchComments(sessionId: String, sessionAuthorId: String) async throws -> [WorkoutSessionComment]
    /// `parent` is the comment it answers, whose author hears about the reply.
    func addComment(_ comment: WorkoutSessionComment, replyingTo parent: WorkoutSessionComment?) async throws
    func deleteComment(id: String) async throws
    func toggleCommentLike(id: String, userId: String, isLiked: Bool) async throws
}

extension CoreInteractor: CommentsInteractor { }
