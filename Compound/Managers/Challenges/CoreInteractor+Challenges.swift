//
//  CoreInteractor+Challenges.swift
//  Compound
//

import Foundation

/// A screen with something to say yes or no to.
@MainActor
protocol InvitationAnswering {
    /// Kept by the reader alone: whoever asked isn't told.
    func declineInvitation(id: String) async throws
}

extension InvitationAnswering {
    func declineInvitation(id: String) async throws { }
}

/// A screen that shows challenges the reader was asked into.
@MainActor
protocol ChallengeJoining: InvitationAnswering {
    /// Those still waiting for an answer.
    var challengeInvitations: [ChallengeModel] { get }
    func joinChallenge(_ challenge: ChallengeModel) async throws
    /// When the last workout counted.
    func challengeLastCountedAt(challengeId: String) -> Date?
}

extension ChallengeJoining {
    /// For a conformer nobody asks.
    var challengeInvitations: [ChallengeModel] { [] }
    func joinChallenge(_ challenge: ChallengeModel) async throws { }
    func challengeLastCountedAt(challengeId: String) -> Date? { nil }
}

extension CoreInteractor: ChallengeJoining {

    var challengeInvitations: [ChallengeModel] {
        guard let userId, challengeManager.userId == userId else { return [] }
        let now = Date()
        return challengeManager.invitations.filter { $0.endsAt > now && isWaiting(id: $0.id, askedBy: $0.ownerId) }
    }

    /// Not said no to, and not from somebody the reader blocked since.
    func isWaiting(id: String, askedBy ownerId: String) -> Bool {
        !privateUserSettings.hasDeclined(id) && currentUser?.hasBlocked(ownerId) != true
    }

    func challengeLastCountedAt(challengeId: String) -> Date? { challengeManager.lastCountedAt[challengeId] }

    func joinChallenge(_ challenge: ChallengeModel) async throws {
        guard let userId else { throw AppError("Not signed in.") }
        try await challengeManager.join(challenge, userId: userId)
    }

    func declineInvitation(id: String) async throws {
        try await updatePrivateUserSettings { $0.decline(id) }
    }

    /// The signed-in user's challenges; empty until the first refresh for this account.
    var challenges: [ChallengeModel] {
        guard let userId, challengeManager.userId == userId else { return [] }
        return challengeManager.challenges
    }

    /// Sessions per member id for one challenge.
    func challengeProgress(challengeId: String) -> [String: Int] {
        challengeManager.progress[challengeId] ?? [:]
    }

    func refreshChallenges() async throws {
        guard let userId else { return }
        try await challengeManager.refresh(userId: userId)
    }

    func refreshChallengeProgress(challengeId: String) async throws {
        try await challengeManager.refreshProgress(challengeId: challengeId)
    }

    func fetchChallenge(id: String) async throws -> ChallengeModel {
        try await challengeManager.fetchChallenge(id: id)
    }

    /// Starts now and runs whole days, with only its owner in it: everyone else is asked.
    @discardableResult
    func createChallenge(_ plan: ChallengePlan) async throws -> ChallengeModel {
        guard let owner = userManager.currentUser else { throw AppError("Not signed in.") }
        let start = Date()
        let end = Calendar.current.date(byAdding: .day, value: plan.durationDays, to: start) ?? start
        let challenge = ChallengeModel(
            ownerId: owner.userId,
            title: plan.title,
            targetSessions: plan.targetSessions,
            startsAt: start,
            endsAt: end,
            memberIds: [owner.userId],
            kind: plan.isTogether ? ChallengeModel.together : nil,
            invitedIds: plan.askedIds.filter { $0 != owner.userId }
        )
        try await challengeManager.createChallenge(challenge)
        return challenge
    }

    func leaveChallenge(id: String) async throws {
        guard let userId else { throw AppError("Not signed in.") }
        try await challengeManager.leaveChallenge(id: id, userId: userId)
    }
}
