import SwiftUI

@MainActor
protocol SocialProfileRouter: WorkoutSessionRowRouter {
    func showFollowersList(delegate: FollowersListDelegate)
    func showWeeklyGoalView()
    func showPersonMoreView(delegate: PersonMoreDelegate)
    func showSettingsView()
    func showEditProfileView(delegate: EditProfileDelegate)
    func showInviteFriendView()
    func showTakeBreakView()
    func showAuthView()
    func showWorkoutTrackerView()
    func showProfileWeekView(delegate: ProfileWeekDelegate)
}

extension CoreRouter: SocialProfileRouter { }
