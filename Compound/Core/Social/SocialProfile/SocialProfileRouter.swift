import SwiftUI

@MainActor
protocol SocialProfileRouter: GlobalRouter, ShareSheetRouter {
    func showFollowersList(delegate: FollowersListDelegate)
    func showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate)
    func showShareToFollowerView(delegate: ShareToFollowerDelegate)
    func showWeeklyGoalView()
    func showSettingsView()
    func showEditProfileView(delegate: EditProfileDelegate)
}

extension CoreRouter: SocialProfileRouter { }
