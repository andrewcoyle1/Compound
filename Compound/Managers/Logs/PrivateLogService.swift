//
//  PrivateLogService.swift
//  Compound
//
//  Everything sent to Mixpanel, Firebase Analytics and Crashlytics passes through here, which leaves
//  out who the user is, what their body measures and what they log. The sync engines and the sign-in
//  package log whole documents, so leaving these out where an event is written would miss some.
//

import Foundation

struct PrivateLogService: LogService {
    let service: any LogService

    /// The names of the parameters that are sent. Anything else stays on the phone, so that a new event can't
    /// send a food, a figure or a name by mistake: add one here only when it says nothing about the person
    /// or what they log.
    private static let sentNames: Set<String> = [
        "user_user_id", "user_is_anonymous", "user_auth_providers", "user_creation_date", "user_creation_version",
        "user_last_sign_in_date", "user_did_complete_onboarding", "user_has_fcm_token",
        "count", "item_count", "reason", "tab", "page", "section", "setting", "source", "stage", "step", "document", "document_id",
        "is_new", "is_enabled", "is_visible", "is_transient", "push_is_authorised", "granted", "code",
        "paywallVariant", "productCount", "hasActiveEntitlement", "userCancelledPurchase", "failedToPurchase"
    ]

    private static let sentPrefixes = ["error", "utility_"]

    static func isSent(_ name: String) -> Bool {
        sentNames.contains(name) || sentPrefixes.contains { name.hasPrefix($0) }
    }

    static func withoutPrivate(_ parameters: [String: Any]) -> [String: Any] {
        parameters.filter { isSent($0.key) }
    }

    private struct Event: LoggableEvent {
        let eventName: String
        let parameters: [String: Any]?
        let type: LogType

        init(_ event: any LoggableEvent) {
            eventName = event.eventName
            parameters = event.parameters.map(PrivateLogService.withoutPrivate)
            type = event.type
        }
    }

    func identifyUser(userId: String, name: String?, email: String?) {
        service.identifyUser(userId: userId, name: nil, email: nil)
    }

    func addUserProperties(dict: [String: Any], isHighPriority: Bool) {
        service.addUserProperties(dict: Self.withoutPrivate(dict), isHighPriority: isHighPriority)
    }

    func deleteUserProfile() {
        service.deleteUserProfile()
    }

    func trackEvent(event: any LoggableEvent) {
        service.trackEvent(event: Event(event))
    }

    func trackScreenView(event: any LoggableEvent) {
        service.trackScreenView(event: Event(event))
    }
}
