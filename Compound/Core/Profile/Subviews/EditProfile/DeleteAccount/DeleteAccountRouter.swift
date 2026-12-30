//
//  DeleteAccountRouter.swift
//  Compound
//

@MainActor
protocol DeleteAccountRouter: GlobalRouter {
    func switchToOnboardingModule()
    func showTakeDataOutView()
}

extension CoreRouter: DeleteAccountRouter { }
