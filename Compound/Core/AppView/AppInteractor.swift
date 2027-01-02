//
//  AppInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

@MainActor
protocol AppInteractor: GlobalInteractor {
    var auth: UserAuthInfo? { get }
    var startingModuleId: String { get }
    var mayKeepData: Bool { get }
    var isAskingToKeepData: Bool { get }
    var coachIsOffered: Bool { get }
    var currentUser: UserModel? { get }
    var userExercises: [ExerciseModel] { get }
    
    func openKeptLogs() async
    func logIn(user: UserAuthInfo, isNewUser: Bool) async throws
    func signInAnonymously() async throws -> (user: UserAuthInfo, isNewUser: Bool)
    func saveUserFCMToken(token: String) async throws
    func applyLocalReminderSettings() async
    func syncAllRemoteDataIfLoggedIn() async
    func hears(_ userId: String) -> Bool
    func refreshWidgetSnapshot(weeklyGoal: Int?)
}

extension CoreInteractor: AppInteractor { }
