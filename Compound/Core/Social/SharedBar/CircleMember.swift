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
    /// Not trained, not the user, and not already nudged today.
    let canNudge: Bool
    /// Finished sessions this week and the person's goal, for the ring round the face.
    var sessionsThisWeek = 0
    var weeklyGoal = CircleWeek.defaultGoal
    var isCurrentUser = false

    var weeklyProgress: Double {
        CircleWeek.progress(sessions: sessionsThisWeek, goal: weeklyGoal)
    }

    var id: String { user.userId }

    var firstName: String { user.firstNameCalculated ?? name }

    var name: String {
        user.commonNameCalculated ?? user.fullNameCalculated ?? String(localized: "Unknown")
    }
}
