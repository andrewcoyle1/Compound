//
//  ActivityNotificationModel.swift
//  Compound
//
//  Created by Andrew Coyle on 08/03/2026.
//

import Foundation

struct ActivityNotificationModel: Identifiable {
    enum ActivityType: String {
        case like
        case comment
        /// Someone started following the user. `sessionId` is empty and `sessionAuthorId` is
        /// the followed user, since there is no session behind it.
        case follow
        /// Someone in the user's circle asked them to train today. Like `follow`, there is no
        /// session behind it: `sessionId` is empty and `sessionAuthorId` is the nudged user.
        case nudge
        /// Someone tagged the user in a comment. `commentText` is that comment.
        case mention
        /// A private profile accepted the user's follow request. Written by the
        /// `onFollowRequestUpdated` Cloud Function, with the accepting user as the actor.
        case followAccepted
        // MARK: - Sharing
        /// Someone shared a workout template or mesocycle with the user. `shareId` is the
        /// `shares/{id}` document, `commentText` the shared item's name, and `sessionId` is empty.
        case share
        // MARK: - Challenges
        /// The user reached a challenge's target. Written by the `onWorkoutSessionEndedForChallenges`
        /// Cloud Function with the user as their own actor; `challengeId` is the challenge and
        /// `commentText` its title.
        case challengeComplete = "challenge_complete"
        /// A friend put the user in their challenge. Written by `onChallengeMembersChanged` with the owner as
        /// the actor; `challengeId` is the challenge and `commentText` its title.
        case challengeAdded = "challenge_added"
        /// A friend asks the user into their challenge, which they are in once they say yes. Written as
        /// `challengeAdded` was, which the server no longer sends.
        case challengeInvited = "challenge_invited"
        /// A friend asks the user into a group. Written by `onGroupChanged`; `groupId` is the group.
        case groupInvited = "group_invited"
    }

    let id: String
    let type: ActivityType
    let actorId: String
    let actorName: String
    let actorImageUrl: String?
    let sessionId: String
    let sessionAuthorId: String
    let commentText: String?
    let dateCreated: Date
    var isRead: Bool
    // MARK: - Sharing
    /// The `shares/{id}` document behind a `.share` notification; nil for every other type.
    var shareId: String?
    // MARK: - CommentLikes
    /// A `.comment` that answers the recipient's own comment rather than one on their workout.
    var isReply: Bool = false
    // MARK: - Challenges
    /// The `challenges/{id}` document behind a notification about a challenge; nil otherwise.
    var challengeId: String?
    /// The `groups/{id}` document behind a `.groupInvited` notification; nil otherwise.
    var groupId: String?
}

extension ActivityNotificationModel {
    /// What is stored for somebody with no name. The stored word is English on every phone.
    static let noName = "Someone"

    static func shownName(_ name: String) -> String { name == noName ? String(localized: "Someone") : name }

    var actorDisplayName: String { Self.shownName(actorName) }

    /// The words the push has, for what is the same on the Notifications screen and the banner.
    var shareTitle: String {
        guard let commentText else { return String(localized: "\(actorDisplayName) shared a workout") }
        return String(localized: "\(actorDisplayName) shared \"\(commentText)\"")
    }

    var challengeAddedTitle: String {
        guard let commentText else { return String(localized: "\(actorDisplayName) added you to a challenge") }
        return String(localized: "\(actorDisplayName) added you to \"\(commentText)\"")
    }

    /// Asked into a group or a challenge.
    var invitedTitle: String {
        type == .groupInvited
            ? String(localized: "\(actorDisplayName) asks you to join a group")
            : String(localized: "\(actorDisplayName) asks you to join a challenge")
    }

    var challengeCompleteTitle: String {
        guard let commentText else { return String(localized: "You finished a challenge") }
        return String(localized: "You finished \(commentText)")
    }

    static var mocks: [ActivityNotificationModel] {
        [
            ActivityNotificationModel(
                id: "mock_like_1",
                type: .like,
                actorId: "actor_1",
                actorName: "Jane Smith",
                actorImageUrl: nil,
                sessionId: "session_1",
                sessionAuthorId: "user_1",
                commentText: nil,
                dateCreated: Date().addingTimeInterval(-3600),
                isRead: false
            ),
            ActivityNotificationModel(
                id: "mock_comment_1",
                type: .comment,
                actorId: "actor_2",
                actorName: "John Doe",
                actorImageUrl: nil,
                sessionId: "session_1",
                sessionAuthorId: "user_1",
                commentText: "Great session!",
                dateCreated: Date().addingTimeInterval(-7200),
                isRead: true
            ),
            ActivityNotificationModel(
                id: "mock_follow_1",
                type: .follow,
                actorId: "actor_3",
                actorName: "Sam Lee",
                actorImageUrl: nil,
                sessionId: "",
                sessionAuthorId: "user_1",
                commentText: nil,
                dateCreated: Date().addingTimeInterval(-600),
                isRead: false
            )
        ]
    }
}
