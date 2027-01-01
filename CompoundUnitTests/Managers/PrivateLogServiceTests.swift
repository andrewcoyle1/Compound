//
//  PrivateLogServiceTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

@Suite("What analytics are sent")
@MainActor
struct PrivateLogServiceTests {

    private final class Recorder: LogService, @unchecked Sendable {
        var identities: [[String?]] = []
        var sent: [[String: Any]] = []
        var names: [String] = []

        func identifyUser(userId: String, name: String?, email: String?) { identities.append([userId, name, email]) }
        func addUserProperties(dict: [String: Any], isHighPriority: Bool) { sent.append(dict) }
        func deleteUserProfile() { }
        func trackEvent(event: any LoggableEvent) { record(event) }
        func trackScreenView(event: any LoggableEvent) { record(event) }

        private func record(_ event: any LoggableEvent) {
            names.append(event.eventName)
            sent.append(event.parameters ?? [:])
        }
    }

    private struct Saved: LoggableEvent {
        let eventName = "user_saveDocument_success"
        let parameters: [String: Any]? = [
            "user_user_id": "u", "user_email": "a@example.com", "uauth_name": "Ann", "uid_display_name": "Ann",
            "submitted_weight_kilograms": 60,
            "food_name": "Oats", "kcal": 380, "session_name": "Push", "query": "oats",
            "user_has_fcm_token": true, "count": 2
        ]
        let type = LogType.info
    }

    @Test("Names, addresses, measurements and logs are left out, however they are sent")
    func leavesOutWhoTheUserIs() {
        let recorder = Recorder()
        let service = PrivateLogService(service: recorder)
        service.identifyUser(userId: "u", name: "Ann", email: "a@example.com")
        service.addUserProperties(dict: ["first_name": "Ann", "push_is_authorised": true], isHighPriority: true)
        service.trackEvent(event: Saved())
        service.trackScreenView(event: Saved())

        #expect(recorder.identities == [["u", nil, nil]])
        #expect(recorder.names == ["user_saveDocument_success", "user_saveDocument_success"])
        #expect(recorder.sent.map { $0.keys.sorted() } == [
            ["push_is_authorised"], ["count", "user_has_fcm_token", "user_user_id"], ["count", "user_has_fcm_token", "user_user_id"]
        ])
    }

    @Test("A profile's own parameters are sent without what they answered")
    func profileParametersAreSafe() {
        for user in UserModel.mocks + [UserModel.mockExisting] {
            #expect(!PrivateLogService.withoutPrivate(user.eventParameters).keys.contains { $0.contains("submitted") })
        }
    }

    @Test("What the app says about the device still gets through")
    func devicePropertiesAreKept() {
        let device = Utilities.offDeviceEventParameters
        #expect(PrivateLogService.withoutPrivate(device).count == device.count)
    }
}
