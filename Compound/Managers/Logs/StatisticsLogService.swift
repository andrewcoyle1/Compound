//
//  StatisticsLogService.swift
//  Compound
//
//  A statistics service that isn't even started until somebody allows statistics, and hears nothing once
//  they stop.
//

import Foundation
import Synchronization
import FirebaseAnalytics
import Mixpanel

final class StatisticsLogService: LogService {
    private let isOn: @Sendable () -> Bool
    private let start: @Sendable () -> any LogService
    private let started = Mutex<(any LogService)?>(nil)

    init(
        _ start: @escaping @Sendable () -> any LogService,
        isOn: @escaping @Sendable () -> Bool = { DataPermissionManager.storedSharesStatistics }
    ) {
        self.isOn = isOn
        self.start = start
    }

    private var service: (any LogService)? {
        guard isOn() else { return nil }
        return started.withLock { started in
            if let started { return started }
            let service = start()
            started = service
            return service
        }
    }

    func identifyUser(userId: String, name: String?, email: String?) {
        service?.identifyUser(userId: userId, name: name, email: email)
    }

    func addUserProperties(dict: [String: Any], isHighPriority: Bool) {
        service?.addUserProperties(dict: dict, isHighPriority: isHighPriority)
    }

    func deleteUserProfile() {
        service?.deleteUserProfile()
    }

    func trackEvent(event: any LoggableEvent) {
        service?.trackEvent(event: event)
    }

    func trackScreenView(event: any LoggableEvent) {
        service?.trackScreenView(event: event)
    }
}

/// The two services collect some things by themselves, so they are told as well. Each remembers it between launches.
enum StatisticsCollection {
    static func set(_ isOn: Bool) {
        if !isOn {
            // Kept on the phone otherwise, so the next person's first events would carry this one's id.
            // Mixpanel's opt-out starts a new id by itself.
            Analytics.setUserID(nil)
            Analytics.resetAnalyticsData()
        }
        Analytics.setAnalyticsCollectionEnabled(isOn)
        guard let mixpanel = Mixpanel.safeMainInstance() else { return }
        if isOn {
            resume(mixpanel)
        } else {
            mixpanel.optOutTracking()
        }
    }

    static func resume(_ mixpanel: MixpanelInstance) {
        if mixpanel.hasOptedOutTracking() { mixpanel.optInTracking() }
    }
}
