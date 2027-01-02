//
//  TabBarInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

@MainActor
protocol TabBarInteractor: GlobalInteractor {
    var activeSession: WorkoutSessionModel? { get }
    var draftMeal: MealLogModel? { get }
    var userId: String? { get }
    func deleteDraftMeal() throws
    var activityNotifications: [ActivityNotificationModel] { get }
    var incomingFollowRequests: [FollowRequestModel] { get }
    func consumePendingDeepLink() -> DeepLink?
    /// Begins today's workout; false when there is none to begin.
    func startTodaysWorkout(isShort: Bool) async throws -> Bool
}

extension CoreInteractor: TabBarInteractor { }
