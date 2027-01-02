//
//  TogetherChallengeTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// A challenge with one target between everyone, and being asked into one.
@MainActor
struct TogetherChallengeTests {

    private func challenge(
        target: Int = 6, members: [String] = ["maya", "me"], asked: [String]? = nil, kind: String? = ChallengeModel.together
    ) -> ChallengeModel {
        ChallengeModel(
            id: "c1", ownerId: "maya", title: "6 Together", targetSessions: target, startsAt: .now.addingTimeInterval(-86_400),
            endsAt: .now.addingTimeInterval(86_400 * 5), memberIds: members, kind: kind, invitedIds: asked
        )
    }

    @Test("The bar holds a plate for each workout, turn by turn, and stops when it is full")
    func bar() {
        let bar = SharedBar.together(challenge(), progress: ["maya": 3, "me": 1], readerId: "me")
        #expect(bar.plates.map(\.personId) == ["maya", "me", "maya", "maya"])
        #expect(bar.total == 6)
        #expect(bar.missing == 2)
        #expect(!bar.isFull)
        #expect(bar.hue(of: "me") == nil, "the reader's plates are the accent")

        let full = SharedBar.together(challenge(), progress: ["maya": 9], readerId: "me")
        #expect(full.plates.count == 6)
        #expect(full.isFull, "the bar is what counts, however it was filled")
    }

    @Test("Each stage of a challenge")
    func stages() {
        #expect(ChallengeStage.of(challenge(members: ["maya"], asked: ["me"]), progress: [:], readerId: "me") == .asked)
        #expect(ChallengeStage.of(challenge(kind: nil), progress: ["me": 9], readerId: "me") == .race)
        #expect(ChallengeStage.of(challenge(), progress: ["me": 2], readerId: "me") == .together)
        #expect(ChallengeStage.of(challenge(), progress: ["me": 2, "maya": 4], readerId: "me") == .filled)
    }

    @Test("What is asked of the reader only when it can be done, and the others don't do it already")
    func moreFromReader() {
        #expect(TogetherMaths.goalsTotal([4, 3], days: 14) == 14)
        #expect(TogetherMaths.moreFromReader(missing: 10, othersGoals: [3, 4], daysLeft: 7) == 3)
        #expect(TogetherMaths.moreFromReader(missing: 7, othersGoals: [3, 4], daysLeft: 7) == nil)
        #expect(TogetherMaths.moreFromReader(missing: 20, othersGoals: [3], daysLeft: 7) == nil)
        let end = Date(timeIntervalSince1970: 1_000_000)
        #expect(TogetherMaths.daysToSpare(lastCounted: end.addingTimeInterval(-100_000), endsAt: end) == 1)
        #expect(TogetherMaths.daysToSpare(lastCounted: nil, endsAt: end) == 0)
    }

    @Test("Someone asked is in it after a yes, and not before")
    func joining() async throws {
        let manager = ChallengeManager(service: MockChallengeService(challenges: [challenge(members: ["maya"], asked: ["me"])]))
        try await manager.refresh(userId: "me")
        #expect(manager.challenges.isEmpty)
        let invitation = try #require(manager.invitations.first)

        try await manager.join(invitation, userId: "me")
        #expect(manager.invitations.isEmpty)
        #expect(manager.challenges.first?.memberIds == ["maya", "me"])
        #expect(manager.challenges.first?.asks("me") == false)
    }

    @Test("A no is kept by the reader alone")
    func declining() {
        var settings = PrivateUserSettings()
        settings.decline("c1")
        settings.decline("c1")
        #expect(settings.hasDeclined("c1"))
        #expect(settings.declinedInvitations == ["c1"])
        (0..<150).forEach { settings.decline("n\($0)") }
        #expect(settings.declinedInvitations?.count == 100)
        #expect(settings.hasDeclined("n149"))
    }
}
