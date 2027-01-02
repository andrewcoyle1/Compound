import SwiftUI

@MainActor
protocol SocialRouter: GlobalRouter, InviteAcceptRouter, WorkoutSessionRowRouter {
    func showProfileViewZoom(transitionId: String?, namespace: Namespace.ID)
    func showNotificationsView()
    func showFindPeopleView()
    func showInviteFriendView()
    func showInviteCodeView()
    func showCirclePeopleView()
    func showBarPeopleView()
    func showTakeBreakView()
    func showSocialProfileView(delegate: SocialProfileDelegate)
    func showSharedItemView(delegate: SharedItemDelegate)
    func showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate)
    func showWorkoutSessionThread(delegate: WorkoutSessionDetailDelegate)
    func showEditUsernameView()
    func showWeeklyGoalView()
    #if DEV || MOCK
    func showDevSettingsView()
    #endif
    // MARK: - Challenges
    func showChallengeDetailView(delegate: ChallengeDetailDelegate)
    func showCreateChallengeView()
    // MARK: - Groups
    func showNewGroupView(delegate: NewGroupDelegate)
    func showGroupInvitationView(delegate: GroupInvitationDelegate)
}

extension CoreRouter: SocialRouter { }
