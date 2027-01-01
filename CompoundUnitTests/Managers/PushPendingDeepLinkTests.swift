//
//  PushPendingDeepLinkTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// A push tapped while the app is not running arrives before any screen is listening, so
/// `PushManager` holds its destination until `logIn` has the managers listening.
@MainActor
struct PushPendingDeepLinkTests {

    private let sessionPayload: [AnyHashable: Any] = [
        "tab": "dashboard", "type": "comment", "session_id": "s1", "session_author_id": "u1"
    ]

    @Test("Test A Pending Link Is Consumed Exactly Once")
    func testAPendingLinkIsConsumedExactlyOnce() {
        let manager = PushManager()
        manager.setReadyForDeepLinks(true)
        manager.storePendingDeepLink(DeepLink(pushUserInfo: sessionPayload))

        #expect(manager.consumePendingDeepLink() == .session(id: "s1", authorId: "u1", openComments: true))
        #expect(manager.consumePendingDeepLink() == nil)
    }

    /// The cold-start order: the tap lands first, sign-in finishes later.
    @Test("Test A Pending Link Waits For Sign In")
    func testAPendingLinkWaitsForSignIn() {
        let manager = PushManager()
        manager.storePendingDeepLink(DeepLink(pushUserInfo: ["type": "follow_request"]))

        #expect(manager.consumePendingDeepLink() == nil)
        #expect(manager.pendingDeepLink == .notifications)

        manager.setReadyForDeepLinks(true)
        #expect(manager.consumePendingDeepLink() == .notifications)
    }

    /// Each opens what it is about. One from a server that sent no ids opens the tab it names, and so does a
    /// nudge, which asks for a workout.
    @Test("Test A Push About A Person, A Share Or A Challenge Opens It", arguments: [
        (["type": "follow", "actor_id": "u1", "tab": "social"], DeepLink.person(id: "u1")),
        (["type": "followAccepted", "actor_id": "u1", "tab": "social"], .person(id: "u1")),
        (["type": "share", "share_id": "h1", "actor_id": "u1", "tab": "social"], .share(id: "h1", senderId: "u1")),
        (["type": "challenge_complete", "challenge_id": "c1", "tab": "social"], .challenge(id: "c1")),
        (["type": "challenge_added", "challenge_id": "c1", "actor_id": "u1", "tab": "social"], .challenge(id: "c1")),
        (["type": "follow", "tab": "social"], .tab(.social)),
        (["type": "share", "share_id": "", "actor_id": "u1", "tab": "social"], .tab(.social)),
        (["type": "nudge", "actor_id": "u1", "tab": "today"], .tab(.today))
    ])
    func testAPushOpensWhatItIsAbout(payload: [String: String], link: DeepLink) {
        #expect(DeepLink(pushUserInfo: payload) == link)
    }

    @Test("Test An Unknown Payload Is Ignored")
    func testAnUnknownPayloadIsIgnored() {
        let manager = PushManager()
        manager.setReadyForDeepLinks(true)
        manager.storePendingDeepLink(DeepLink(pushUserInfo: ["tab": "nutrition"]))

        manager.storePendingDeepLink(DeepLink(pushUserInfo: ["body": "hello", "tab": "sleep"]))

        #expect(manager.consumePendingDeepLink() == .tab(.nutrition))
    }

    /// A link meant for the previous account must not route the next one.
    @Test("Test Sign Out Drops The Pending Link")
    func testSignOutDropsThePendingLink() {
        let manager = PushManager()
        manager.storePendingDeepLink(.tab(.progress))

        manager.setReadyForDeepLinks(false)
        manager.setReadyForDeepLinks(true)

        #expect(manager.consumePendingDeepLink() == nil)
    }
}
