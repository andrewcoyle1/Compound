//
//  ReviewPrompt.swift
//  Compound
//
//  Asking for an App Store review after the third real workout, from a count kept on this
//  device.
//

import Foundation

/// The decisions, pure so they can be tested without a device or StoreKit.
enum ReviewPromptPolicy {
    static let reviewAfterSessions = 3
    /// No second request inside this window, whether the first came from here or from Profile's
    /// "Rate us" row — both stamp the same date.
    static let cooldown: TimeInterval = 120 * 24 * 60 * 60

    /// A finished workout worth counting: not a pre-completed rest day, and at least one set done.
    static func counts(_ session: WorkoutSessionModel) -> Bool {
        !session.isRestDay && session.exercises.contains { exercise in
            exercise.sets.contains { $0.completedAt != nil }
        }
    }

    static func shouldRequestReview(completedSessions: Int, lastRequestedAt: Date, now: Date, isUITesting: Bool) -> Bool {
        !isUITesting
            && completedSessions >= reviewAfterSessions
            && now.timeIntervalSince(lastRequestedAt) >= cooldown
    }
}

/// Where the count lives.
struct ReviewPromptStore {
    static let completedSessionsKey = "review_prompt_completed_sessions"

    var defaults: UserDefaults = .standard

    var completedSessions: Int { defaults.integer(forKey: Self.completedSessionsKey) }

    /// Counts a saved session if it was a real one, and answers whether to ask for a review now.
    func recordFinishedSession(_ session: WorkoutSessionModel, lastRequestedAt: Date, now: Date = .now, isUITesting: Bool) -> Bool {
        guard ReviewPromptPolicy.counts(session) else { return false }
        let count = completedSessions + 1
        defaults.set(count, forKey: Self.completedSessionsKey)
        return ReviewPromptPolicy.shouldRequestReview(
            completedSessions: count,
            lastRequestedAt: lastRequestedAt,
            now: now,
            isUITesting: isUITesting
        )
    }
}

/// Called once a finished workout has saved. It only keeps the count.
/// Asking for a rating moved to `ReviewMoment`: after the workout that completes the
/// week's goal, or the seventh day in a row of food logging, not after the third workout.
@MainActor
func recordFinishedSessionForReviewPrompt(_ session: WorkoutSessionModel) {
    _ = ReviewPromptStore().recordFinishedSession(
        session,
        lastRequestedAt: AppStoreRatingsHelper.lastRatingsRequestReviewDate,
        isUITesting: Utilities.isUITesting
    )
}
