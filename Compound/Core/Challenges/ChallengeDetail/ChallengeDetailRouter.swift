//
//  ChallengeDetailRouter.swift
//  Compound
//

@MainActor
protocol ChallengeDetailRouter: GlobalRouter {
    func showSocialProfileView(delegate: SocialProfileDelegate)
    func showCreateChallengeView()
}

extension CoreRouter: ChallengeDetailRouter { }
