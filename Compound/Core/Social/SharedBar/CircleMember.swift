//
//  CircleMember.swift
//  Compound
//

import Foundation

/// One person of the circle, derived by `SocialPresenter.circleMembers`.
struct CircleMember: Identifiable {
    let user: UserModel
    /// Finished a non-rest session today, by the device's calendar.
    let trainedToday: Bool
    /// Not trained, follows the user back, and not already nudged today.
    let canNudge: Bool
    /// Only someone who follows the user back is on the bar, or can be nudged.
    var followsBack = false
    /// Finished sessions this week and the person's goal, for the ring round the face.
    var sessionsThisWeek = 0
    var weeklyGoal = CircleWeek.defaultGoal
    var isCurrentUser = false
    /// The day they are back, while they are on a break: their plates are off the bar.
    var awayUntil: Date?

    var isAway: Bool { awayUntil != nil }

    var weeklyProgress: Double {
        CircleWeek.progress(sessions: sessionsThisWeek, goal: weeklyGoal)
    }

    var id: String { user.userId }

    var firstName: String { user.firstNameCalculated ?? name }

    var name: String {
        user.commonNameCalculated ?? user.fullNameCalculated ?? String(localized: "Unknown")
    }
}
