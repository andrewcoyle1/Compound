//
//  CoachModels.swift
//  Compound
//
//  The AI coach's conversations, as the `coachChat` Cloud Function stores them in
//  `users/{uid}/coach_chats`, and what the app sends it. The function writes every chat; the app
//  only reads and deletes them. See docs/specs/ai-coach.md.
//

import Foundation

struct CoachChat: DataSyncModelProtocol, Equatable {
    let id: String
    let title: String
    let createdAt: Date
    let updatedAt: Date
    let contextKind: String?
    let messages: [CoachMessage]
    /// The day a Today chat is about, as `yyyy-MM-dd`. Only the function writes it.
    var day: String?

    enum CodingKeys: String, CodingKey {
        case id, title, messages, day
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case contextKind = "context_kind"
    }

    static var mocks: [CoachChat] {
        let now = Date()
        let yesterday = now.addingDays(-1)
        return [
            CoachChat(
                id: yesterday.dayKey, title: "Am I losing at the rate I planned?", createdAt: yesterday,
                updatedAt: yesterday, contextKind: CoachContext.Kind.weightTrend.rawValue,
                messages: [
                    CoachMessage(id: "m3", role: .user, text: "Am I losing at the rate I planned?", createdAt: yesterday),
                    CoachMessage(
                        id: "m4", role: .assistant,
                        text: "Yes. Your trend weight fell from **73.1 kg** to **72.3 kg** in eight weeks.",
                        createdAt: yesterday, blocks: CoachBlock.mocks(answerId: "m4", day: yesterday)
                    )
                ],
                day: yesterday.dayKey
            ),
            CoachChat(
                id: "chat-1", title: "Why has my weight stalled?", createdAt: now.addingDays(-9),
                updatedAt: now.addingDays(-9), contextKind: CoachContext.Kind.weightTrend.rawValue,
                messages: [
                    CoachMessage(id: "m1", role: .user, text: "Why has my weight stalled?", createdAt: now.addingDays(-9)),
                    CoachMessage(
                        id: "m2", role: .assistant,
                        text: "Over the last three weeks you averaged 2,310 kcal against an estimated expenditure of 2,290 kcal, so you've been at maintenance. Based on your weigh-ins and meal logs since 14 September.",
                        createdAt: now.addingDays(-9)
                    )
                ]
            )
        ]
    }
}

struct CoachMessage: Codable, Equatable, Identifiable, Sendable {
    enum Role: String, Codable, Sendable {
        case user, assistant
    }

    let id: String
    let role: Role
    let text: String
    let createdAt: Date
    /// What the coach drew under its answer. Absent when it drew nothing.
    var blocks: [CoachBlock]?

    enum CodingKeys: String, CodingKey {
        case id, role, text, blocks
        case createdAt = "created_at"
    }
}

extension CoachMessage {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        role = try container.decode(Role.self, forKey: .role)
        text = try container.decode(String.self, forKey: .text)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        // One that can't be read is left out: the answer's text still stands.
        blocks = try? container.decodeIfPresent(ReadableList<CoachBlock>.self, forKey: .blocks)?.elements
    }
}

/// Where the coach was opened from. The server uses it to start from the right data, and the chat
/// screen to suggest the first questions.
struct CoachContext: Equatable, Sendable {

    enum Kind: String, Codable, Sendable {
        case today
        case weightTrend = "weight_trend"
        case exercise
        case session
        case checkIn = "check_in"
        case nutritionDay = "nutrition_day"
        case weeklyReview = "weekly_review"
        case mesocycle
        case expenditure
        case muscleGroup = "muscle_group"
    }

    let kind: Kind
    /// The exercise template, session or muscle the screen is about.
    var id: String?
    /// The day, as `yyyy-MM-dd`, for a day's nutrition.
    var date: String?
    /// What the screen shows, for the chat's header: "Barbell Bench Press".
    var title: String?

    static let today = CoachContext(kind: .today)

    /// The questions offered before the first message.
    var suggestedQuestions: [String] {
        switch kind {
        case .today:
            return [
                String(localized: "How did my training go this week?"),
                String(localized: "What should I eat today to hit my protein?"),
                String(localized: "Am I on track for my goal?")
            ]
        case .weightTrend:
            return [
                String(localized: "Why has my weight changed this month?"),
                String(localized: "Am I losing at the rate I planned?"),
                String(localized: "What does my trend say about my calories?")
            ]
        case .exercise:
            return [
                String(localized: "Is this lift still progressing?"),
                String(localized: "Should I deload this exercise?"),
                String(localized: "What should I aim for next session?")
            ]
        case .session:
            return [
                String(localized: "How did this workout compare to last time?"),
                String(localized: "Did I set any records?"),
                String(localized: "What should I change next time?")
            ]
        case .checkIn:
            return [
                String(localized: "Why did my targets change?"),
                String(localized: "How did this week go?"),
                String(localized: "What should I focus on next week?")
            ]
        case .nutritionDay:
            return [
                String(localized: "How did I do against my targets?"),
                String(localized: "What can I eat to close my protein gap?"),
                String(localized: "Which meal had the most calories?")
            ]
        case .weeklyReview:
            return [
                String(localized: "Summarize my week"),
                String(localized: "What went well and what didn't?"),
                String(localized: "What should I change next week?")
            ]
        case .mesocycle:
            return [
                String(localized: "How is this block going?"),
                String(localized: "Am I recovering well enough?"),
                String(localized: "What should my next block focus on?")
            ]
        case .expenditure:
            return [
                String(localized: "How is my expenditure estimated?"),
                String(localized: "Why did my expenditure change?"),
                String(localized: "What should my calories be?")
            ]
        case .muscleGroup:
            return [
                String(localized: "Am I training this muscle enough?"),
                String(localized: "Which exercises hit this muscle?"),
                String(localized: "How has its volume changed?")
            ]
        }
    }
}

/// One question for the coach.
struct CoachQuestion: Equatable, Sendable {
    /// The day the chat is for, as `yyyy-MM-dd`, or an older chat's id.
    let chatId: String
    let message: String
    let context: CoachContext
    /// Asks the chat's last question once more, for an answer that replaces its last.
    var isAgain = false
}

/// Why the coach could not answer, in the terms the chat screen acts on.
enum CoachError: LocalizedError, Equatable {
    /// No agreement to share data with the provider yet, or it was withdrawn.
    case consentRequired
    case premiumRequired
    /// The server asks for a subscription while the app sells none (`PremiumAccess.isPaywallOn`).
    case notOnThisAccount
    /// The day's messages are used up.
    case dailyLimitReached
    /// Too many in a minute.
    case tooManyAtOnce
    /// The chat's day has ended.
    case pastDay
    case unavailable
    case failed

    var errorDescription: String? {
        switch self {
        case .consentRequired: return String(localized: "Allow the coach to read your data to continue.")
        case .premiumRequired: return String(localized: "The coach is part of Premium.")
        case .notOnThisAccount: return String(localized: "The coach isn't available on this account yet.")
        case .dailyLimitReached: return String(localized: "You've used today's coach messages. More tomorrow.")
        case .tooManyAtOnce: return String(localized: "You're sending messages quickly. Wait a minute and try again.")
        case .pastDay: return String(localized: "That day has ended. Ask in today's chat.")
        case .unavailable: return String(localized: "The coach isn't available right now. Try again in a moment.")
        case .failed: return String(localized: "The coach couldn't answer. Try again.")
        }
    }
}

extension CoachError {
    /// Whether asking the same again could go better.
    var canRetry: Bool {
        self != .dailyLimitReached && self != .notOnThisAccount
    }
}

/// An answer as it arrives. `finished` comes last, with the whole of it, which may have come with
/// no `text` before.
enum CoachStreamEvent: Equatable, Sendable {
    /// It has started to read something, or with `show_block` to draw.
    case reading(tool: String)
    case text(String)
    case block(CoachBlock)
    case finished(CoachAnswer)
}

struct CoachAnswer: Equatable, Sendable {
    let messageId: String
    let text: String
    let remainingToday: Int
    var blocks: [CoachBlock] = []
}
