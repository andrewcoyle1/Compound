//
//  AuthInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

@MainActor
protocol AuthInteractor {
    var currentUser: UserModel? { get }
    var isPremium: Bool { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var userMeals: [MealLogModel] { get }
    var bodyMeasurements: [BodyMeasurementEntry] { get }
    func signInApple() async throws -> (user: UserAuthInfo, isNewUser: Bool)
    func signInGoogle() async throws -> (user: UserAuthInfo, isNewUser: Bool)
    func logIn(user: UserAuthInfo, isNewUser: Bool) async throws
    func updateUser(data: [String: any DMCodableSendable]) async throws
    func saveWorkoutSession(_ session: WorkoutSessionModel) async throws
    func saveMeal(_ meal: MealLogModel) async throws
    func saveBodyMeasurement(bodyMeasurement: BodyMeasurementEntry) async throws
    func trackEvent(event: LoggableEvent)
    func trackScreenEvent(event: LoggableEvent)
}

extension CoreInteractor: AuthInteractor { }
