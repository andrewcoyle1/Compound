//
//  WelcomeRouter.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

@MainActor
protocol WelcomeRouter: GlobalRouter {
    func showAuthView(delegate: AuthDelegate)
    func showSubscriptionView()
    func switchToCoreModule()
}

extension CoreRouter: WelcomeRouter { }
