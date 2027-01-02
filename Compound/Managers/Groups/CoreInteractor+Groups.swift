//
//  CoreInteractor+Groups.swift
//  Compound
//

import Foundation

/// A screen that shows groups, or joins or makes one.
@MainActor
protocol GroupSharing: InvitationAnswering {
    var groups: [FriendGroup] { get }
    /// Those still waiting for an answer.
    var groupInvitations: [FriendGroup] { get }
    /// Each member's week, by member id.
    func groupWeeks(groupId: String) -> [String: GroupWeek]
    func refreshGroups() async throws
    func refreshGroupWeeks(groupId: String) async throws
    func fetchGroup(id: String) async throws -> FriendGroup
    func createGroup(name: String, askedIds: [String]) async throws -> FriendGroup
    func ask(_ userIds: [String], into group: FriendGroup) async throws
    func joinGroup(_ group: FriendGroup) async throws
    func leaveGroup(_ group: FriendGroup) async throws
}

extension GroupSharing {
    /// For a conformer in no group.
    var groups: [FriendGroup] { [] }
    var groupInvitations: [FriendGroup] { [] }
    func groupWeeks(groupId: String) -> [String: GroupWeek] { [:] }
    func refreshGroups() async throws { }
    func refreshGroupWeeks(groupId: String) async throws { }
    func fetchGroup(id: String) async throws -> FriendGroup { throw URLError(.fileDoesNotExist) }
    func createGroup(name: String, askedIds: [String]) async throws -> FriendGroup { throw URLError(.fileDoesNotExist) }
    func ask(_ userIds: [String], into group: FriendGroup) async throws { }
    func joinGroup(_ group: FriendGroup) async throws { }
    func leaveGroup(_ group: FriendGroup) async throws { }
}

extension CoreInteractor: GroupSharing {

    var groups: [FriendGroup] {
        guard let userId, groupManager.userId == userId else { return [] }
        return groupManager.groups
    }

    var groupInvitations: [FriendGroup] {
        guard let userId, groupManager.userId == userId else { return [] }
        return groupManager.invitations.filter { isWaiting(id: $0.id, askedBy: $0.ownerId) }
    }

    func groupWeeks(groupId: String) -> [String: GroupWeek] { groupManager.weeks[groupId] ?? [:] }

    func refreshGroups() async throws {
        guard let userId else { return }
        try await groupManager.refresh(userId: userId, week: ownGroupWeek())
    }

    func refreshGroupWeeks(groupId: String) async throws { try await groupManager.refreshWeeks(groupId: groupId) }

    func fetchGroup(id: String) async throws -> FriendGroup { try await groupManager.fetchGroup(id: id) }

    func createGroup(name: String, askedIds: [String]) async throws -> FriendGroup {
        guard let userId else { throw AppError("Not signed in.") }
        let group = FriendGroup(ownerId: userId, name: name, memberIds: [userId], invitedIds: askedIds.filter { $0 != userId })
        try await groupManager.create(group, week: ownGroupWeek())
        return group
    }

    func ask(_ userIds: [String], into group: FriendGroup) async throws { try await groupManager.ask(userIds, into: group) }

    func joinGroup(_ group: FriendGroup) async throws {
        guard let userId else { throw AppError("Not signed in.") }
        try await groupManager.join(group, userId: userId, week: ownGroupWeek())
    }

    func leaveGroup(_ group: FriendGroup) async throws {
        guard let userId else { throw AppError("Not signed in.") }
        try await groupManager.leave(group, userId: userId)
    }

    /// The reader's week as their groups see it, with a workout that is just being finished.
    private func ownGroupWeek(with finished: WorkoutSessionModel? = nil) -> GroupWeek? {
        guard let currentUser else { return nil }
        let others = workoutSessions.filter { $0.id != finished?.id }
        return GroupWeek.make(user: currentUser, sessions: others + (finished.map { [$0] } ?? []))
    }

    /// Not waited for: the plate can arrive after the workout is saved, and the next visit to Social puts right
    /// what went wrong here.
    func putOnGroupBars(_ finished: WorkoutSessionModel) {
        guard let userId, let week = ownGroupWeek(with: finished) else { return }
        Task {
            do {
                try await groupManager.share(finished: week, userId: userId)
            } catch {
                trackEvent(eventName: "Groups_ShareWeek_Fail", parameters: error.eventParameters, type: .warning)
            }
        }
    }
}
