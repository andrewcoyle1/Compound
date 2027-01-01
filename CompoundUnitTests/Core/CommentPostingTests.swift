//
//  CommentPostingTests.swift
//  CompoundUnitTests
//

import Testing
import SwiftUI
@testable import Compound

/// Words that can't be sent, and who hears about a reply.
@MainActor
struct CommentPostingTests {

    private final class Interactor: SpyGlobalInteractor, CommentsInteractor {
        var currentUser: UserModel? = UserModel(userId: "me")
        var followingUsers: [UserModel] = []
        var fetched: [WorkoutSessionComment] = []

        func getUser(userId: String) async throws -> UserModel { throw URLError(.fileDoesNotExist) }
        func fetchComments(sessionId: String, sessionAuthorId: String) async throws -> [WorkoutSessionComment] { fetched }
        private(set) var added: [String] = []
        func addComment(_ comment: WorkoutSessionComment, replyingTo parent: WorkoutSessionComment?) async throws { added.append(comment.text) }
        func deleteComment(id: String) async throws { }

        func report(
            contentType: ReportContentType,
            contentId: String,
            authorUserId: String?,
            reason: ReportReason,
            notes: String?
        ) async throws { }
    }

    private final class Router: CommentsRouter {
        let router: AnyRouter = TestRouting.anyRouter
        func showAlert(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) { }
        func showSimpleAlert(title: String, subtitle: String?) { }
    }

    private func comment(
        _ id: String,
        author: String = "friend",
        sessionAuthor: String = "owner",
        parentId: String? = nil
    ) -> WorkoutSessionComment {
        WorkoutSessionComment(
            id: id,
            sessionId: "session-1",
            sessionAuthorId: sessionAuthor,
            authorId: author,
            authorName: "Jane",
            authorImageUrl: nil,
            text: "Nice",
            dateCreated: Date(timeIntervalSince1970: 0),
            parentId: parentId
        )
    }

    private func makeScreen(fetched: [WorkoutSessionComment]) -> (CommentsPresenter, Interactor) {
        let interactor = Interactor()
        interactor.fetched = fetched
        let presenter = CommentsPresenter(
            interactor: interactor,
            router: Router(),
            delegate: CommentsDelegate(session: WorkoutSessionModel.mock)
        )
        presenter.withPreviewState(comments: fetched)
        return (presenter, interactor)
    }

    // MARK: - Words that can't be sent

    @Test("A comment with a blocked word is kept as a draft and never sent")
    func blockedWord() async {
        let (presenter, interactor) = makeScreen(fetched: [])
        // In ROT13, as the list is.
        let word = String("encvfg".map { Character(UnicodeScalar(97 + (($0.asciiValue ?? 97) - 97 + 13) % 26)) })
        presenter.commentDraft = word
        presenter.onSendPressed()
        #expect(presenter.commentDraft == word)
        #expect(presenter.comments.isEmpty)
        #expect(interactor.trackedEventNames.contains("CommentsView_BlockedWord"))

        presenter.commentDraft = "Strong!"
        presenter.onSendPressed()
        #expect(await TestManagers.eventually { interactor.added == ["Strong!"] })
    }

    // MARK: - Reply notifications

    @Test("Test A Reply Tells The Parents Author As A Reply And The Session Author As A Comment")
    func testAReplyTellsTheParentsAuthorAsAReplyAndTheSessionAuthorAsAComment() {
        let reply = comment("r1", author: "writer", parentId: "p1")

        let sent = reply.activityNotifications(parentAuthorId: "parent")

        #expect(sent.map(\.userId) == ["owner", "parent"])
        #expect(sent.allSatisfy { $0.notification.type == .comment && $0.notification.commentText == "Nice" })
        #expect(sent.first { $0.userId == "parent" }?.notification.isReply == true)
        #expect(sent.first { $0.userId == "owner" }?.notification.isReply == false)
    }

    @Test("Test A Reply To Yourself Or To The Session Author Sends No Reply")
    func testAReplyToYourselfOrToTheSessionAuthorSendsNoReply() {
        let toSelf = comment("r1", author: "writer", parentId: "p1").activityNotifications(parentAuthorId: "writer")
        #expect(toSelf.map(\.userId) == ["owner"])
        #expect(toSelf.allSatisfy { !$0.notification.isReply })

        let toOwner = comment("r2", author: "writer", parentId: "p1").activityNotifications(parentAuthorId: "owner")
        #expect(toOwner.map(\.userId) == ["owner"])
        #expect(toOwner.allSatisfy { !$0.notification.isReply })
    }

    @Test("Test A Top Level Comment Is Never A Reply")
    func testATopLevelCommentIsNeverAReply() {
        let sent = comment("c1", author: "writer").activityNotifications(parentAuthorId: nil)
        #expect(sent.map(\.userId) == ["owner"])
        #expect(sent.allSatisfy { !$0.notification.isReply })
    }
}
