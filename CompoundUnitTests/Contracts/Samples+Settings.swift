//
//  Samples+Settings.swift
//  CompoundUnitTests
//
//  The private settings sample behind contracts/firestore/private_user_settings.
//

import Foundation
@testable import Compound

extension Samples {
    static let fullPrivateSettings = PrivateUserSettings(
        fcmToken: "fcm-token",
        socialPushLikes: false,
        socialPushComments: true,
        socialPushFollows: false,
        socialPushNudges: true,
        socialPushMentions: false,
        socialPushShares: true,
        reminderHour: 7,
        timezone: "Europe/London",
        socialPushStreakReminder: true,
        socialPushWeeklyDigest: false,
        weekStreak: 12,
        weekSessions: 3,
        weekGoal: 4,
        weekEndsAt: date("2026-10-18T23:00:00.000Z"),
        lastTrainedAt: date("2026-10-13T17:45:30.250Z"),
        weekSpares: 1,
        workoutStartedAt: date("2026-10-13T17:02:10.500Z"),
        socialPushChallenges: true,
        pushComeBackReminders: false,
        pushMealReminders: true,
        coachConsent: true,
        coachConsentAt: date("2026-09-01T12:00:00.500Z"),
        coachEnabled: false, mutedUserIds: ["user_followed_2"], barUserIds: ["user_followed_1"],
        trainingDays: [1, 3, 5], trainingCue: "After work", trainingCueMinutes: 1050,
        trainingIdentity: "who trains 3 times a week", pushTrainingReminders: true,
        trainingBreaks: [TrainingBreak(from: date("2026-08-03T23:00:00.000Z"), until: date("2026-08-17T23:00:00.000Z"))],
        declinedInvitations: ["challenge_contract_full"]
    )
}
