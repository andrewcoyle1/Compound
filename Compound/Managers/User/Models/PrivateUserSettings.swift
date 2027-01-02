//
//  PrivateUserSettings.swift
//  Compound
//

import Foundation

/// `users/{uid}/private/settings`: the fields only the owner may read. The public user document is
/// readable by every signed-in user, so the push token and push opt-outs live here instead. The
/// key names are the contract with `pushRecipientSettings` in `functions/lib.js`.
struct PrivateUserSettings: DataSyncModelProtocol, Equatable {

    static let documentId = "settings"

    /// Not stored: the document id is fixed, so the document holds only the fields below.
    var id: String = PrivateUserSettings.documentId
    /// The last device to sign in, for the apps and functions that know of one. Every device's own is in
    /// `fcm_tokens`, which no model holds: each device adds and removes itself there (`UserManager`).
    var fcmToken: String?
    var socialPushLikes: Bool?
    var socialPushComments: Bool?
    var socialPushFollows: Bool?
    var socialPushNudges: Bool?
    var socialPushMentions: Bool?
    var socialPushShares: Bool?
    // MARK: - ScheduledPush
    /// Local hour (0-23) for the streak reminder; nil means `defaultReminderHour`.
    var reminderHour: Int?
    /// IANA identifier, written with the push token, so the scheduled pushes know the user's clock.
    var timezone: String?
    var socialPushStreakReminder: Bool?
    var socialPushWeeklyDigest: Bool?
    // MARK: - WeeklyStreak
    /// The app's `WeeklyStreak`, written for `streakReminder` in `functions/`, which cannot work out
    /// the user's weeks itself: it does not know their first weekday.
    var weekStreak: Int?
    var weekSessions: Int?
    var weekGoal: Int?
    /// The instant this week ends on the user's calendar.
    var weekEndsAt: Date?
    var lastTrainedAt: Date?
    /// Spare weeks held: while there is one, a short week ends nothing, and the reminder stays quiet.
    var weekSpares: Int?
    /// When the workout under way began, so that no reminder to train comes during it.
    var workoutStartedAt: Date?
    // MARK: - Challenges
    var socialPushChallenges: Bool?
    // MARK: - LocalReminders
    /// The come-back reminders, which this app no longer sends. Kept because the older apps still read it.
    var pushComeBackReminders: Bool?
    /// Breakfast, lunch and dinner reminders. Absent means never answered: off, and offered once.
    var pushMealReminders: Bool?
    // MARK: - Coach
    /// Agreement to share this account's data with the AI coach's provider. `false` once withdrawn:
    /// saves merge, so a withdrawal is written rather than the field removed. `coachChat` in
    /// `functions/` gates on it being `true`.
    var coachConsent: Bool?
    /// When it was last given, kept for the record.
    var coachConsentAt: Date?
    /// Whether the coach shows in the app at all. Absent means on. Written by the React Native app;
    /// kept here so a save from this one does not lose it.
    var coachEnabled: Bool?
    // MARK: - Friends
    /// People the reader stays friends with and hears less from. Saves merge, so clearing it writes an
    /// empty list rather than nil. The server reads it too, and sends no push for them.
    var mutedUserIds: [String]?
    /// Who the reader chose for the shared bar. None means whoever trained last.
    var barUserIds: [String]?
    // MARK: - TrainingHabit
    /// The weekdays picked to train on, Monday 1 to Sunday 7, and the rest of the plan `TrainingHabit`
    /// reads. Saves merge, so stopping writes an empty list. Nothing on the server reads any of it.
    var trainingDays: [Int]?
    /// The moment to train at, in the person's words: "After work".
    var trainingCue: String?
    /// That moment, in minutes after midnight.
    var trainingCueMinutes: Int?
    /// Who they are becoming, in their words: "who trains 3 times a week".
    var trainingIdentity: String?
    /// The reminders on those days, scheduled on the device. Absent means off.
    var pushTrainingReminders: Bool?
    /// Breaks from training, the one under way and those before it, oldest first. `streakReminder` and the
    /// nudges in `functions/` read them. Saves merge, so taking the last one away writes an empty list.
    var trainingBreaks: [TrainingBreak]?
    // MARK: - Invitations
    /// The challenges and groups the reader said no to, oldest first. Nobody else can tell: whoever asked
    /// still sees them as asked.
    var declinedInvitations: [String]?

    enum CodingKeys: String, CodingKey {
        case fcmToken = "fcm_token"
        case socialPushLikes = "social_push_likes"
        case socialPushComments = "social_push_comments"
        case socialPushFollows = "social_push_follows"
        case socialPushNudges = "social_push_nudges"
        case socialPushMentions = "social_push_mentions"
        case socialPushShares = "social_push_shares"
        // MARK: - ScheduledPush
        case reminderHour = "reminder_hour"
        case timezone
        case socialPushStreakReminder = "social_push_streak_reminder"
        case socialPushWeeklyDigest = "social_push_weekly_digest"
        // MARK: - WeeklyStreak
        case weekStreak = "week_streak"
        case weekSessions = "week_sessions"
        case weekGoal = "week_goal"
        case weekEndsAt = "week_ends_at"
        case lastTrainedAt = "last_trained_at"
        case weekSpares = "week_spares"
        case workoutStartedAt = "workout_started_at"
        // MARK: - Challenges
        case socialPushChallenges = "social_push_challenges"
        // MARK: - LocalReminders
        case pushComeBackReminders = "push_come_back_reminders"
        case pushMealReminders = "push_meal_reminders"
        // MARK: - Coach
        case coachConsent = "coach_consent"
        case coachConsentAt = "coach_consent_at"
        case coachEnabled = "coach_enabled"
        // MARK: - Friends
        case mutedUserIds = "muted_user_ids"
        case barUserIds = "bar_user_ids"
        // MARK: - TrainingHabit
        case trainingDays = "training_days"
        case trainingCue = "training_cue"
        case trainingCueMinutes = "training_cue_minutes"
        case trainingIdentity = "training_identity"
        case pushTrainingReminders = "push_training_reminders"
        case trainingBreaks = "training_breaks"
        case declinedInvitations = "declined_invitations"
    }

    var eventParameters: [String: Any] {
        ["user_has_fcm_token": (fcmToken?.count ?? 0) > 0]
    }

    /// The field that opts out of pushes for one kind of social activity. Must match
    /// `SOCIAL_PUSH_PREFERENCE_KEYS` in `functions/lib.js`.
    static func socialPushKey(for type: ActivityNotificationModel.ActivityType) -> CodingKeys {
        switch type {
        case .like: return .socialPushLikes
        case .comment: return .socialPushComments
        case .follow, .followAccepted: return .socialPushFollows
        case .nudge: return .socialPushNudges
        case .mention: return .socialPushMentions
        case .share: return .socialPushShares
        case .challengeComplete, .challengeAdded, .challengeInvited, .groupInvited: return .socialPushChallenges
        }
    }

    private static func keyPath(for type: ActivityNotificationModel.ActivityType) -> WritableKeyPath<Self, Bool?> {
        switch type {
        case .like: \.socialPushLikes
        case .comment: \.socialPushComments
        case .follow, .followAccepted: \.socialPushFollows
        case .nudge: \.socialPushNudges
        case .mention: \.socialPushMentions
        case .share: \.socialPushShares
        case .challengeComplete, .challengeAdded, .challengeInvited, .groupInvited: \.socialPushChallenges
        }
    }

    /// On unless the user has switched it off.
    func isSocialPushEnabled(for type: ActivityNotificationModel.ActivityType) -> Bool {
        self[keyPath: Self.keyPath(for: type)] ?? true
    }

    func settingSocialPush(_ type: ActivityNotificationModel.ActivityType, isEnabled: Bool) -> Self {
        var copy = self
        copy[keyPath: Self.keyPath(for: type)] = isEnabled
        return copy
    }
}

// MARK: - ScheduledPush

extension PrivateUserSettings {
    /// Must match `DEFAULT_REMINDER_HOUR` in `functions/lib.js`.
    static let defaultReminderHour = 19

    /// Off until chosen: offered once, at a two-week streak. Absent means never answered. The server
    /// reads it the same way (`isStreakReminderDue` in `functions/lib.js`).
    var isStreakReminderEnabled: Bool { socialPushStreakReminder ?? false }

    /// Off until chosen, as the server reads it.
    var isWeeklyDigestEnabled: Bool { socialPushWeeklyDigest ?? false }
}

// MARK: - Friends

extension PrivateUserSettings {
    func hasMuted(_ userId: String) -> Bool { mutedUserIds?.contains(userId) ?? false }

    mutating func setMuted(_ isMuted: Bool, _ userId: String) {
        let others = (mutedUserIds ?? []).filter { $0 != userId }
        mutedUserIds = isMuted ? others + [userId] : others
    }

    /// The oldest are forgotten first: by then what they were about has long ended.
    private static let mostDeclined = 100

    func hasDeclined(_ id: String) -> Bool { declinedInvitations?.contains(id) ?? false }

    mutating func decline(_ id: String) {
        declinedInvitations = Array(((declinedInvitations ?? []).filter { $0 != id } + [id]).suffix(Self.mostDeclined))
    }
}

// MARK: - LocalReminders

extension PrivateUserSettings {
    var isMealRemindersEnabled: Bool { pushMealReminders ?? false }
}
