//
//  PushTokenService.swift
//  Compound
//

import FirebaseMessaging

/// This device's push address.
@MainActor
protocol PushTokenService {
    func currentToken() async throws -> String
    /// Pushes sent to the old address stop arriving, and the next one asked for is new.
    func deleteToken() async throws
}

struct FirebasePushTokenService: PushTokenService {
    func currentToken() async throws -> String { try await Messaging.messaging().token() }
    func deleteToken() async throws { try await Messaging.messaging().deleteToken() }
}
