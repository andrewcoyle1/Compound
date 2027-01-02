//
//  MockHealthService.swift
//  Compound
//
//  Created by Andrew Coyle on 06/10/2025.
//

#if canImport(HealthKit)
import HealthKit

struct MockHealthService: HealthService {
    
    let delay: Double
    let showError: Bool
    let canRequestAuthorisationTest: Bool
    /// What Apple Health "holds" for the onboarding fill buttons; nil stands for nothing stored.
    var dateOfBirth: Date?
    var sex: Gender?
    var heightCentimeters: Double?
    var weightKilograms: Double?
    var activities: [HealthActivity] = []
    var asleep: [DateInterval] = []

    init(delay: Double = 0.0, showError: Bool = false, canRequestAuthorisation: Bool = true) {
        self.delay = delay
        self.showError = showError
        self.canRequestAuthorisationTest = canRequestAuthorisation
    }

    /// Four weeks of seven hours and ten minutes, and last night's five hours and twenty.
    static func afterAShortNight(now: Date = Date(), calendar: Calendar = .current) -> MockHealthService {
        var service = MockHealthService(canRequestAuthorisation: false)
        service.asleep = (0...28).compactMap { nights in
            guard let day = calendar.date(byAdding: .day, value: -nights, to: calendar.startOfDay(for: now)) else { return nil }
            return DateInterval(start: day, duration: (nights == 0 ? 320 : 430) * 60)
        }
        return service
    }
    
    private func tryShowError() throws {
        if showError {
            throw URLError(.unknown)
        }
    }
    
    func canRequestAuthorisation() -> Bool {
        canRequestAuthorisationTest
    }
    
    func requestAuthorisation(for scope: HealthDataScope) async throws {
        try await Task.sleep(for: .seconds(delay))
        try tryShowError()
    }
    
    func needsAuthorisationForRequiredTypes() -> Bool {
        true
    }
    
    func getHealthStore() -> HKHealthStore {
        HKHealthStore()
    }

    func readDateOfBirth() -> Date? { dateOfBirth }
    func readSex() -> Gender? { sex }
    func readLatestHeightCentimeters() async -> Double? { heightCentimeters }
    func readLatestWeightKilograms() async -> Double? { weightKilograms }
    func canReadSleep() -> Bool { !asleep.isEmpty }
    func readAsleep(in interval: DateInterval) async throws -> [DateInterval] {
        try tryShowError()
        return asleep.filter(interval.intersects)
    }
    func readActivities() async throws -> [HealthActivity] {
        try tryShowError()
        return activities
    }
    func activityChanges() -> AsyncStream<Void> { AsyncStream { $0.finish() } }
}
#endif
