//
//  CoachInteractor.swift
//  Compound
//

import Foundation

@MainActor
protocol CoachInteractor: GlobalInteractor {
    var isPremium: Bool { get }
    var isPaywallOn: Bool { get }
    var coachIsOn: Bool { get }
    var coachHasConsented: Bool { get }
    var coachChats: [CoachChat] { get }
    var coachRemainingToday: Int? { get }
    func coachSetIsOn(_ isOn: Bool) async throws
    func coachChat(id: String) -> CoachChat?
    func coachGiveConsent() async throws
    func coachWithdrawConsent() async throws
    func coachDeleteChat(id: String) async throws
    func coachAsk(_ question: CoachQuestion) -> AsyncThrowingStream<CoachStreamEvent, Error>

    // MARK: - The buttons under an answer
    var currentUser: UserModel? { get }
    var allExercises: [ExerciseModel] { get }
    var activeSession: WorkoutSessionModel? { get }
    var draftMeal: MealLogModel? { get }
    func startBlankWorkout() async throws
    func deleteActiveSession() throws
    func deleteDraftMeal() throws
}

extension CoreInteractor: CoachInteractor {
    var coachIsOn: Bool { coachManager.isOn }
    var coachHasConsented: Bool { coachManager.hasConsented }
    var coachChats: [CoachChat] { coachManager.chats }
    var coachRemainingToday: Int? { coachManager.remainingToday }

    func coachSetIsOn(_ isOn: Bool) async throws {
        try await coachManager.setIsOn(isOn)
    }

    func coachChat(id: String) -> CoachChat? {
        coachManager.chat(id: id)
    }

    func coachGiveConsent() async throws {
        try await coachManager.giveConsent()
    }

    func coachWithdrawConsent() async throws {
        try await coachManager.withdrawConsent()
    }

    func coachDeleteChat(id: String) async throws {
        try await coachManager.deleteChat(id: id)
    }

    func coachAsk(_ question: CoachQuestion) -> AsyncThrowingStream<CoachStreamEvent, Error> {
        coachManager.ask(question)
    }
}
