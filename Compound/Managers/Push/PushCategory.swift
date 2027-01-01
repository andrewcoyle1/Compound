//
//  PushCategory.swift
//  Compound
//
//  The kinds of push the server names in `category`. They have no buttons: they give a phone that hides
//  previews something better to show than "Notification".
//

import UserNotifications

enum PushCategory: String, CaseIterable {
    case like = "social_like"
    case comment = "social_comment"
    case mention = "social_mention"
    case follow = "social_follow"
    case followRequest = "social_follow_request"
    case followAccepted = "social_followAccepted"
    case nudge = "social_nudge"
    case share = "social_share"
    case challengeComplete = "social_challenge_complete"
    case challengeAdded = "social_challenge_added"
    case challengeInvited = "social_challenge_invited"
    case groupInvited = "social_group_invited"
    case streakReminder = "streak_reminder"
    case weeklyDigest = "weekly_digest"

    private var hiddenPreview: String {
        switch self {
        case .like: String(localized: "New like")
        case .comment: String(localized: "New comment")
        case .mention: String(localized: "New mention")
        case .follow: String(localized: "New follower")
        case .followRequest: String(localized: "New follow request")
        case .followAccepted: String(localized: "Follow request accepted")
        case .nudge: String(localized: "A nudge to train")
        case .share: String(localized: "A friend shared something")
        case .challengeComplete: String(localized: "Challenge finished")
        case .challengeAdded, .challengeInvited: String(localized: "New challenge")
        case .groupInvited: String(localized: "New group")
        case .streakReminder, .weeklyDigest: String(localized: "About your week")
        }
    }

    static var categories: Set<UNNotificationCategory> {
        Set(allCases.map {
            UNNotificationCategory(
                identifier: $0.rawValue, actions: [], intentIdentifiers: [], hiddenPreviewsBodyPlaceholder: $0.hiddenPreview, options: []
            )
        })
    }
}
