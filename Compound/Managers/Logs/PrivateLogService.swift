//
//  PrivateLogService.swift
//  Compound
//
//  Everything sent to Mixpanel, Firebase Analytics and Crashlytics passes through here, which leaves
//  out who the user is and what their body measures. The sync engines and the sign-in package log
//  whole profiles, so leaving these out where an event is written would miss some.
//

import Foundation

struct PrivateLogService: LogService {
    let service: any LogService

    /// Parts of the names of parameters that say who someone is, or describe their body.
    private static let privateParts = [
        "email", "phone", "display_name", "first_name", "last_name", "full_name", "common_name", "username",
        "uauth_name",
        "photo_url", "profile_image", "date_of_birth", "gender", "height_cent", "weight_kilo",
        "blocked_user_ids", "following_ids", "fcm_token"
    ]

    /// The app's own name and the kind of device, which only look private.
    private static let aboutTheApp: Set<String> = ["utility_app_display_name", "utility_is_iphone"]

    static func isPrivate(_ name: String) -> Bool {
        let name = name.lowercased()
        // "Has a push token" says neither.
        return !name.contains("_has_") && !aboutTheApp.contains(name) && privateParts.contains { name.contains($0) }
    }

    static func withoutPrivate(_ parameters: [String: Any]) -> [String: Any] {
        parameters.filter { !isPrivate($0.key) }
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
