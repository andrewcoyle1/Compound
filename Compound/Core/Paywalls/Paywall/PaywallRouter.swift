import SwiftUI

@MainActor
protocol PaywallRouter: PaywallExitsRouter {
    func switchToCoreModule()
}

extension CoreRouter: PaywallRouter { }
