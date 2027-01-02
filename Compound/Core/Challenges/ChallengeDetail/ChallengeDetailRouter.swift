//
//  ChallengeDetailRouter.swift
//  Compound
//

@MainActor
protocol ChallengeDetailRouter: GlobalRouter, ShareSheetRouter {
    func showSocialProfileView(delegate: SocialProfileDelegate)
    func showCreateChallengeView()
}

extension CoreRouter: ChallengeDetailRouter { }
