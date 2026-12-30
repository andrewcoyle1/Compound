//
//  CoachManager.swift
//  Compound
//
//  The AI coach: a read-only chat about this account's own training, nutrition and body data,
//  answered by the `coachChat` Cloud Function, which reads the data itself. Premium only, after
//  the user agrees to share their data with the provider. See docs/specs/ai-coach.md.
//

import Foundation

@Observable
@MainActor
class CoachManager {

    private let service: CoachService
    private let chatSyncEngine: CollectionSyncEngine<CoachChat>
    private let users: UserManager

    /// What the function said was left after the last answer, and the day it said so.
    private var lastLeft: (day: String, count: Int)?

    /// What is left of today's messages; `nil` until an answer today.
    var remainingToday: Int? {
        lastLeft?.day == Date().dayKey ? lastLeft?.count : nil
    }

    /// The local-persistence name of the chats. Here rather than in `Keys` because it is not a
    /// secret, and must stay stable like the others.
    static let chatsManagerKey = "coach_chats"

    init(service: CoachService, chatSyncEngine: CollectionSyncEngine<CoachChat>, users: UserManager) {
        self.service = service
        self.chatSyncEngine = chatSyncEngine
        self.users = users
    }

    // MARK: - Lifecycle

    func signIn() async {
        await chatSyncEngine.startListening()
    }

    func signOut() {
        chatSyncEngine.stopListening()
        lastLeft = nil
    }

    // MARK: - Chats

    var chats: [CoachChat] {
        chatSyncEngine.currentCollection
    }

    func chat(id: String) -> CoachChat? {
        chatSyncEngine.currentCollection.first { $0.id == id }
    }

    func deleteChat(id: String) async throws {
        try await chatSyncEngine.deleteDocument(id: id)
    }

    // MARK: - Settings

    /// Whether the app offers the coach at all. On until it is switched off.
    var isOn: Bool {
        users.privateSettings.coachEnabled ?? true
    }

    func setIsOn(_ isOn: Bool) async throws {
        try await users.updatePrivateSettings { $0.coachEnabled = isOn }
    }

    // MARK: - Consent

    var hasConsented: Bool {
        users.privateSettings.coachConsent == true
    }

    func giveConsent() async throws {
        try await users.updatePrivateSettings {
            $0.coachConsent = true
            $0.coachConsentAt = .now
        }
    }

    /// Stops the coach reading anything, then deletes every chat. The flag goes first: a chat that
    /// failed to delete is worth less than consent that failed to be withdrawn.
    func withdrawConsent() async throws {
        try await users.updatePrivateSettings { $0.coachConsent = false }
        for chat in chatSyncEngine.currentCollection {
            try await chatSyncEngine.deleteDocument(id: chat.id)
        }
        // Then any that had not loaded here.
        for chat in try await chatSyncEngine.getCollectionAsync(behavior: .alwaysFetch) {
            try await chatSyncEngine.deleteDocument(id: chat.id)
        }
    }

    // MARK: - Asking

    /// Streams the answer to one question. The function stores both sides of the exchange, so the
    /// saved chat catches up through its listener; the caller shows the stream meanwhile.
    func ask(_ question: CoachQuestion) -> AsyncThrowingStream<CoachStreamEvent, Error> {
        let upstream = service.ask(question)
        return AsyncThrowingStream { continuation in
            let task = Task { @MainActor in
                do {
                    for try await event in upstream {
                        if case .finished(let answer) = event {
                            self.lastLeft = (Date().dayKey, answer.remainingToday)
                        }
                        continuation.yield(event)
                    }
                    continuation.finish()
                } catch {
                    if case CoachError.dailyLimitReached = error { self.lastLeft = (Date().dayKey, 0) }
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
