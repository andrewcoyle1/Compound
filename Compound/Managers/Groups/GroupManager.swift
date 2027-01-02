//
//  GroupManager.swift
//  Compound
//

import SwiftUI

@MainActor
protocol GroupService {
    func fetchGroups(userId: String) async throws -> [FriendGroup]
    /// Every group `userId` is asked into and isn't in.
    func fetchInvitations(userId: String) async throws -> [FriendGroup]
    func fetchGroup(id: String) async throws -> FriendGroup
    /// By member id.
    func fetchWeeks(groupId: String) async throws -> [String: GroupWeek]
    func createGroup(_ group: FriendGroup) async throws
    /// Only its owner may.
    func ask(_ userIds: [String], into groupId: String) async throws
    func joinGroup(id: String, userId: String) async throws
    /// Passes it on first when `userId` owns it and somebody else is in it, and deletes it when nobody is.
    func leaveGroup(_ group: FriendGroup, userId: String) async throws
    func saveWeek(_ week: GroupWeek, groupId: String, userId: String) throws
}

@Observable
@MainActor
final class GroupManager {
    private let service: GroupService

    /// The account these are for. Nil until the first refresh.
    private(set) var userId: String?
    /// By name.
    private(set) var groups: [FriendGroup] = []
    /// Groups the user was asked into. Some may have been said no to.
    private(set) var invitations: [FriendGroup] = []
    /// By group, then by member.
    private(set) var weeks: [String: [String: GroupWeek]] = [:]

    init(service: GroupService) {
        self.service = service
    }

    /// Everything Social shows. `week` is the user's own, which the others see.
    func refresh(userId: String, week: GroupWeek?) async throws {
        try await loadGroups(userId: userId)
        invitations = try await service.fetchInvitations(userId: userId).filter { $0.asks(userId) }
        for group in groups {
            weeks[group.id] = try await service.fetchWeeks(groupId: group.id)
        }
        if let week { try share(week, userId: userId) }
    }

    /// As a workout ends, which can be before Social was ever open.
    func share(finished week: GroupWeek, userId: String) async throws {
        if self.userId != userId { try await loadGroups(userId: userId) }
        try share(week, userId: userId)
    }

    private func loadGroups(userId: String) async throws {
        let fetched = try await service.fetchGroups(userId: userId)
        if self.userId != userId {
            weeks = [:]
            invitations = []
        }
        self.userId = userId
        groups = Self.sorted(fetched)
        weeks = weeks.filter { id, _ in fetched.contains { $0.id == id } }
    }

    /// Written only where it isn't what the group already has.
    private func share(_ week: GroupWeek, userId: String) throws {
        for group in groups where weeks[group.id]?[userId] != week {
            try service.saveWeek(week, groupId: group.id, userId: userId)
            weeks[group.id, default: [:]][userId] = week
        }
    }

    func fetchGroup(id: String) async throws -> FriendGroup { try await service.fetchGroup(id: id) }

    func create(_ group: FriendGroup, week: GroupWeek?) async throws {
        try await service.createGroup(group)
        if userId == nil { userId = group.ownerId }
        keep(group)
        if let week { try share(week, userId: group.ownerId) }
    }

    func ask(_ userIds: [String], into group: FriendGroup) async throws {
        try await service.ask(userIds, into: group.id)
        var asked = group
        asked.invitedIds += userIds.filter { !group.invitedIds.contains($0) }
        keep(asked)
    }

    func join(_ group: FriendGroup, userId: String, week: GroupWeek?) async throws {
        try await service.joinGroup(id: group.id, userId: userId)
        var joined = group
        joined.memberIds.append(userId)
        joined.invitedIds.removeAll { $0 == userId }
        keep(joined)
        invitations.removeAll { $0.id == group.id }
        if self.userId == nil { self.userId = userId }
        if let week { try share(week, userId: userId) }
    }

    func leave(_ group: FriendGroup, userId: String) async throws {
        try await service.leaveGroup(group, userId: userId)
        groups.removeAll { $0.id == group.id }
        weeks[group.id] = nil
    }

    /// The others' weeks, which can be read only once the yes has reached the server.
    func refreshWeeks(groupId: String) async throws {
        weeks[groupId] = try await service.fetchWeeks(groupId: groupId)
    }

    private func keep(_ group: FriendGroup) {
        groups = Self.sorted(groups.filter { $0.id != group.id } + [group])
    }

    private static func sorted(_ groups: [FriendGroup]) -> [FriendGroup] {
        groups.sorted { ($0.name.localizedLowercase, $0.id) < ($1.name.localizedLowercase, $1.id) }
    }
}

// MARK: - Mock

@MainActor
final class MockGroupService: GroupService {
    private(set) var groups: [FriendGroup]
    private(set) var weeks: [String: [String: GroupWeek]]

    init(groups: [FriendGroup] = FriendGroup.mocks, weeks: [String: [String: GroupWeek]] = FriendGroup.mockWeeks) {
        self.groups = groups
        self.weeks = weeks
    }

    func fetchGroups(userId: String) async throws -> [FriendGroup] { groups.filter { $0.memberIds.contains(userId) } }
    func fetchInvitations(userId: String) async throws -> [FriendGroup] { groups.filter { $0.asks(userId) } }
    func fetchGroup(id: String) async throws -> FriendGroup { groups[try index(of: id)] }
    func fetchWeeks(groupId: String) async throws -> [String: GroupWeek] { weeks[groupId] ?? [:] }
    func createGroup(_ group: FriendGroup) async throws { groups.append(group) }

    func ask(_ userIds: [String], into groupId: String) async throws {
        groups[try index(of: groupId)].invitedIds += userIds
    }

    func joinGroup(id: String, userId: String) async throws {
        let index = try index(of: id)
        groups[index].memberIds.append(userId)
        groups[index].invitedIds.removeAll { $0 == userId }
    }

    func leaveGroup(_ group: FriendGroup, userId: String) async throws {
        let index = try index(of: group.id)
        groups[index].memberIds.removeAll { $0 == userId }
        weeks[group.id]?[userId] = nil
        if let next = groups[index].memberIds.first {
            if group.ownerId == userId { groups[index].ownerId = next }
        } else {
            groups.remove(at: index)
        }
    }

    func saveWeek(_ week: GroupWeek, groupId: String, userId: String) throws { weeks[groupId, default: [:]][userId] = week }

    private func index(of id: String) throws -> Int {
        guard let index = groups.firstIndex(where: { $0.id == id }) else { throw URLError(.fileDoesNotExist) }
        return index
    }
}
