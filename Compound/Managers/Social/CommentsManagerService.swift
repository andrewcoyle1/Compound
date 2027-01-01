//
//  CommentsManagerService.swift
//  Compound
//
//  Created by Andrew Coyle on 08/03/2026.
//

@MainActor
protocol CommentsManagerService {
    func fetchComments(sessionId: String, sessionAuthorId: String) async throws -> [WorkoutSessionComment]
    func addComment(_ comment: WorkoutSessionComment) async throws
    func deleteComment(id: String) async throws
}
